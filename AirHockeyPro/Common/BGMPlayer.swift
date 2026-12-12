import AVFoundation
import QuartzCore

/// BGM（iOS 版で追加。曲は Tools/make_bgm.py で合成し、m4a にして Resources/Music に置く）。
///
/// - 画面ごとに曲を切り替える。同じ曲なら止めずに流し続ける（HOME ↔ 履歴画面）
/// - 曲はつなぎ目なくくり返す。切り替えは短くフェードする
/// - 対戦の曲には「緊張の層」（残り 10 秒・延長戦）を同じ速さで重ねておき、音量だけで出し入れする
/// - ゴールの演出中は音量を下げる。試合の一時停止・アプリが裏に回ったときは止め、戻ったら続きから
/// - 音の設定は効果音と同じ（他のアプリの音楽を止めず、消音スイッチに従う）
///
/// m4a（AAC）は頭に数十ミリ秒の無音が入り、そのままくり返すとつなぎ目に隙間ができる。
/// そこで曲ファイルの前後には 1 周の続きを「のりしろ」として付けてあり（Tools/make_bgm.py）、
/// ここでは読み込んだ音から、先頭から margin 進んだところのちょうど 1 周ぶんを切り出してくり返す。
/// 頭の無音の長さが何フレームでも、切り出した 1 周はつなぎ目なくつながる
final class BGMPlayer {
    static let shared = BGMPlayer()

    /// rawValue は Resources/Music の曲のファイル名（m4a。なければ wav）
    enum Track: String {
        case title = "title_bgm"     // タイトル
        case menu = "menu_bgm"       // HOME・履歴
        case ready = "ready_bgm"     // 2 人対戦の準備
        case play = "play_bgm"       // 対戦
        case result = "result_bgm"   // 結果
    }

    /// 対戦の曲に重ねる緊張の層（対戦の曲と同じ長さ・速さ）
    private static let tensionName = "play_tension_bgm"

    /// 1 周のフレーム数（44.1 kHz。Tools/make_bgm.py が書き出すときに表示する値）
    private static let loopFrames: [String: AVAudioFrameCount] = [
        "title_bgm": 1_323_000,
        "menu_bgm": 1_628_308,
        "ready_bgm": 882_000,
        "play_bgm": 1_209_600,
        "play_tension_bgm": 1_209_600,
        "result_bgm": 756_000,
    ]
    /// 曲ファイルの前後の「のりしろ」のフレーム数（Tools/make_bgm.py の MARGIN と同じ）
    private static let margin: AVAudioFramePosition = 8192

    /// BGM 全体の音量（効果音を邪魔しないよう控えめ）
    private let volume: Float = 0.6
    /// ゴールの演出中に下げる割合
    private let duckRatio: Float = 0.4

    private let engine = AVAudioEngine()
    /// 曲の読み込み（m4a を PCM に戻す）はメインスレッドの外で
    private let loadQueue = DispatchQueue(label: "BGMPlayer.load", qos: .userInitiated)

    private(set) var current: Track?
    /// 曲を切り替えるたびに増やす（読み込み中に切り替わったら、古い読み込みの結果は捨てる）
    private var generation = 0
    private var main: Voice?
    private var tension: Voice?
    /// フェードアウト中（消えたら外す）
    private var fading: [Voice] = []

    private var isTensionOn = false
    private var isDucked = false
    /// 試合の一時停止で止めているか
    private var isPausedByGame = false
    /// アプリが裏に回って止めているか
    private var isPausedByBackground = false

    private var rampTimer: Timer?

    private init() {
        // 出力先が変わる（イヤホンを抜くなど）とエンジンが止まるので、いまの曲を頭から鳴らし直す
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                               queue: .main) { [weak self] _ in
            self?.restart()
        }
    }

    // MARK: - 切り替え

    /// 曲を切り替える。同じ曲が流れていれば何もしない
    func play(_ track: Track, fadeIn: TimeInterval = 0.4) {
        guard track != current else { return }
        stop(fade: 0.3)
        current = track
        isTensionOn = false
        isDucked = false
        isPausedByGame = false
        load(track, fadeIn: fadeIn)
    }

    /// 曲を止める（fade 秒で消す）
    func stop(fade: TimeInterval = 0.3) {
        generation += 1
        current = nil
        isTensionOn = false
        isDucked = false
        isPausedByGame = false
        for voice in [main, tension].compactMap({ $0 }) {
            if fade > 0, voice.node.isPlaying {
                fading.append(voice)
                ramp(voice, to: 0, over: fade) { [weak self] in self?.remove(voice) }
            } else {
                remove(voice)
            }
        }
        main = nil
        tension = nil
    }

    // MARK: - 対戦中

    /// 緊張の層を出す・消す（残り 10 秒・延長戦）
    func setTension(_ on: Bool) {
        guard current == .play, on != isTensionOn else { return }
        isTensionOn = on
        if let tension { ramp(tension, to: tensionVolume, over: on ? 0.8 : 0.4) }
    }

    /// ゴールの演出中は音量を下げる
    func setDucked(_ on: Bool) {
        guard current != nil, on != isDucked else { return }
        isDucked = on
        let fade: TimeInterval = on ? 0.15 : 0.5
        if let main { ramp(main, to: mainVolume, over: fade) }
        if let tension { ramp(tension, to: tensionVolume, over: fade) }
    }

    /// 試合の一時停止
    func setPausedByGame(_ paused: Bool) {
        guard current != nil, paused != isPausedByGame else { return }
        isPausedByGame = paused
        applyPause()
    }

    /// アプリが前に出た・裏に回った
    func setAppActive(_ active: Bool) {
        guard isPausedByBackground == active else { return }
        isPausedByBackground = !active
        applyPause()
    }

    // MARK: - 読み込みと再生

    private var mainVolume: Float { volume * (isDucked ? duckRatio : 1) }
    private var tensionVolume: Float { isTensionOn ? mainVolume : 0 }

    private func load(_ track: Track, fadeIn: TimeInterval) {
        let token = generation
        let names = track == .play ? [track.rawValue, Self.tensionName] : [track.rawValue]
        loadQueue.async { [weak self] in
            let buffers = names.map(Self.loadLoop)
            DispatchQueue.main.async {
                guard let self, token == self.generation, let first = buffers.first, let mainBuffer = first else { return }
                self.start(main: mainBuffer, tension: buffers.count > 1 ? buffers[1] : nil, fadeIn: fadeIn)
            }
        }
    }

    private func start(main mainBuffer: AVAudioPCMBuffer, tension tensionBuffer: AVAudioPCMBuffer?,
                       fadeIn: TimeInterval) {
        let mainVoice = attach(mainBuffer)
        main = mainVoice
        if let tensionBuffer {
            tension = attach(tensionBuffer)
        }
        // 裏に回っていてまだ鳴らせなくても、音量は先に決めておく（戻ったら applyPause が鳴らす）
        ramp(mainVoice, to: mainVolume, over: fadeIn)
        if let tension { tension.node.volume = tensionVolume }
        guard startEngineIfNeeded() else { return }
        if !isPausedByGame && !isPausedByBackground {
            playTogether()
        }
    }

    /// 曲のファイルを PCM に戻し、のりしろを除いたちょうど 1 周を返す
    private static func loadLoop(_ name: String) -> AVAudioPCMBuffer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a")
                ?? Bundle.main.url(forResource: name, withExtension: "wav"),
              let file = try? AVAudioFile(forReading: url),
              let whole = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                           frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        do {
            try file.read(into: whole)
        } catch {
            return nil
        }
        guard let loop = loopFrames[name],
              AVAudioFramePosition(whole.frameLength) >= margin + AVAudioFramePosition(loop),
              let source = whole.floatChannelData,
              let out = AVAudioPCMBuffer(pcmFormat: whole.format, frameCapacity: loop),
              let destination = out.floatChannelData else { return whole }
        out.frameLength = loop
        for channel in 0..<Int(whole.format.channelCount) {
            destination[channel].update(from: source[channel] + Int(margin), count: Int(loop))
        }
        return out
    }

    private func attach(_ buffer: AVAudioPCMBuffer) -> Voice {
        let voice = Voice()
        engine.attach(voice.node)
        engine.connect(voice.node, to: engine.mainMixerNode, format: buffer.format)
        voice.node.volume = 0
        voice.node.scheduleBuffer(buffer, at: nil, options: .loops)
        return voice
    }

    private func remove(_ voice: Voice) {
        voice.node.stop()
        engine.detach(voice.node)
        fading.removeAll { $0 === voice }
    }

    @discardableResult
    private func startEngineIfNeeded() -> Bool {
        if engine.isRunning { return true }
        guard !isPausedByBackground else { return false }
        do {
            try engine.start()
            return true
        } catch {
            return false
        }
    }

    /// 対戦の曲と緊張の層を同じ瞬間に鳴らし始める（一時停止からの再開も同じ）
    private func playTogether() {
        let voices = [main, tension].compactMap { $0 }
        guard !voices.isEmpty, engine.isRunning else { return }
        let start = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.05))
        voices.forEach { $0.node.play(at: start) }
    }

    /// どちらかの理由で止めるべきなら止め、どちらもなければ続きから鳴らす
    private func applyPause() {
        let voices = [main, tension].compactMap { $0 }
        if isPausedByBackground {
            if engine.isRunning { engine.pause() }
            return
        }
        guard !voices.isEmpty || !fading.isEmpty else { return }
        guard startEngineIfNeeded() else { return }
        if isPausedByGame {
            voices.forEach { $0.node.pause() }
        } else if voices.contains(where: { !$0.node.isPlaying }) {
            voices.forEach { $0.node.pause() }
            playTogether()
        }
    }

    /// エンジンが止まったとき：いまの曲を、緊張の層・音量を下げた状態も含めて頭から鳴らし直す
    private func restart() {
        guard let track = current else { return }
        let tensionWas = isTensionOn, duckedWas = isDucked, pausedWas = isPausedByGame
        let leftovers = fading   // remove が fading を書き換えるので、写してから
        leftovers.forEach(remove)
        stop(fade: 0)
        play(track, fadeIn: 0.3)
        isTensionOn = tensionWas
        isDucked = duckedWas
        isPausedByGame = pausedWas
    }

    // MARK: - 音量の変化（フェード）

    private func ramp(_ voice: Voice, to value: Float, over duration: TimeInterval, then done: (() -> Void)? = nil) {
        voice.ramp(to: value, over: duration, then: done)
        guard rampTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.stepRamps() }
        RunLoop.main.add(timer, forMode: .common)
        rampTimer = timer
    }

    private func stepRamps() {
        let now = CACurrentMediaTime()
        var anyActive = false
        for voice in [main, tension].compactMap({ $0 }) + fading where voice.step(now: now) {
            anyActive = true
        }
        if !anyActive {
            rampTimer?.invalidate()
            rampTimer = nil
        }
    }

    /// 鳴らしている 1 本（プレイヤーと、その音量の変化）
    private final class Voice {
        let node = AVAudioPlayerNode()
        private var from: Float = 0
        private var to: Float = 0
        private var startTime: CFTimeInterval = 0
        private var length: CFTimeInterval = 0
        private var done: (() -> Void)?

        func ramp(to value: Float, over duration: TimeInterval, then done: (() -> Void)?) {
            from = node.volume
            to = value
            startTime = CACurrentMediaTime()
            length = max(duration, 0.001)
            self.done = done
        }

        /// 音量を進める。まだ変化の途中なら true
        func step(now: CFTimeInterval) -> Bool {
            guard length > 0 else { return false }
            let k = Float(min((now - startTime) / length, 1))
            node.volume = from + (to - from) * k
            guard k >= 1 else { return true }
            length = 0
            let finished = done
            done = nil
            finished?()
            return false
        }
    }
}
