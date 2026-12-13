import AVFoundation
import QuartzCore

/// 効果音（Android 版の SoundPool に相当）。
///
/// 鳴らす瞬間に止まらないよう AVAudioEngine で鳴らす（パックの計算と同じ流れから呼ばれるため）。
/// - 起動時に全部の音を PCM に読み込んでおく（mp3 の展開や頭出しを鳴らすときにしない）
/// - エンジンは動かしたままにして、音の出力が休まないようにする（無音のあとの 1 音目が遅れない）
/// - play() は読み込んだ音を声（AVAudioPlayerNode）に渡すだけで、すぐ戻る
/// - 同じ形式（サンプルレート・チャンネル数）の音は声を共有し、空いている声から使う。
///   全部ふさがっていたら、いちばん早く鳴り終わる声を止めて使う
final class SoundPlayer {
    static let shared = SoundPlayer()

    /// rawValue は Resources/Sounds の音のファイル名（mp3 か wav）
    enum Effect: String, CaseIterable {
        case wallBounce = "wall_sound"              // パックが壁で跳ね返った
        case smallMalletHit = "small_mallet_sound"  // 最小のマレットで打った
        case middleMalletHit = "middle_mallet_sound" // 最小・最大以外の大きさで打った
        case bigMalletHit = "big_mallet_sound"      // 最大のマレットで打った
        case point = "score_sound"                  // 得点が入った
        case countdown = "count_sound"              // 試合開始のカウントダウン 3・2・1
        case go = "go_sound"                        // 試合開始の GO!
        // ここから下は iOS 版で追加した音
        case button = "button_sound"                // ボタンを押した（OtoLogic の素材）
        case intro = "intro_sound"                  // 対戦カード（対戦画面の前の 3.4 秒）
        case overtime = "overtime_sound"            // 時間切れで同点 → OVERTIME
        case timeUp = "timeup_sound"                // 時間切れで決着 → TIME UP
        case titleHit = "title_hit_sound"           // タイトル画面：ロゴが叩きつけられる
        case whoosh = "whoosh_sound"                // 帯が差し込む・飛び去る（タイトル・結果画面）
        case win = "win_sound"                      // 結果画面：WIN が飛び出す
        case resultScore = "score_pop_sound"        // 結果画面：得点が出る
        case tick = "tick_sound"                    // 時間制の残り 5 秒から 1 秒ごとの「ピッ」
        case matchPoint = "matchpoint_sound"        // 先取点で「あと 1 点」になった（MATCH POINT）
        case panelOpen = "panel_open_sound"         // HOME：ルールのパネルを開いた
        case panelClose = "panel_close_sound"       // HOME：ルールのパネルを閉じた
        case pause = "pause_sound"                  // 対戦中：中断した（中断画面が出る）
        case resume = "resume_sound"                // 対戦中：中断画面を閉じた（このあと再開の 3・2・1）
        case titleVoice = "title_voice"             // タイトル画面：「AIR HOCKEY PRO」のナレーション（ElevenLabs の声そのまま）
    }

    /// 同じ形式の音で同時に鳴らせる数
    private let voicesPerFormat = 8

    /// 音を鳴らす声。busyUntil は鳴り終わる予定の時刻（CACurrentMediaTime）
    private final class Voice {
        let node = AVAudioPlayerNode()
        var busyUntil: CFTimeInterval = 0
    }

    /// 同じ形式の音で共有する声
    private final class VoiceGroup {
        let format: AVAudioFormat
        let voices: [Voice]

        init(format: AVAudioFormat, count: Int) {
            self.format = format
            voices = (0..<count).map { _ in Voice() }
        }

        /// 空いている声。なければいちばん早く鳴り終わる声
        func pick(now: CFTimeInterval) -> Voice {
            voices.first { $0.busyUntil <= now }
                ?? voices.min { $0.busyUntil < $1.busyUntil }!
        }
    }

    private var engine = AVAudioEngine()
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private var groups: [VoiceGroup] = []
    /// 効果音ごとに使う声の組（groups の添字）
    private var groupOfEffect: [Effect: Int] = [:]
    private var isPrepared = false
    /// アプリが前に出ているか（裏に回っている間はエンジンを止めておく）
    private var isAppActive = true
    private var observers: [NSObjectProtocol] = []

    private init() {}

    func prepare() {
        guard !isPrepared else { return }
        isPrepared = true

        configureSession()
        loadBuffers()
        buildEngine()
        observeAudioSystem()
    }

    func play(_ effect: Effect) {
        guard let buffer = buffers[effect], let index = groupOfEffect[effect] else { return }
        guard ensureRunning() else { return }

        let now = CACurrentMediaTime()
        let voice = groups[index].pick(now: now)
        // 鳴っている途中の声なら、その音を止めてこの音に替える
        voice.node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !voice.node.isPlaying {
            voice.node.play()
        }
        voice.busyUntil = now + Double(buffer.frameLength) / buffer.format.sampleRate
    }

    /// アプリが前に出た・裏に回った（裏では音の出力を休ませて電池を使わない）
    func setAppActive(_ active: Bool) {
        guard isPrepared, isAppActive != active else { return }
        isAppActive = active
        if active {
            _ = ensureRunning()
        } else {
            // 止めておけば、戻ったときに ensureRunning() が声を空にして動かし直す
            engine.stop()
        }
    }

    // MARK: - 下ごしらえ

    private func configureSession() {
        // 他のアプリの音楽を止めず、消音スイッチにも従う
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    /// 全部の音を PCM に読み込み、形式ごとに声の組を割り当てる
    private func loadBuffers() {
        for effect in Effect.allCases {
            let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "mp3")
                ?? Bundle.main.url(forResource: effect.rawValue, withExtension: "wav")
            guard let url,
                  let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil,
                  buffer.frameLength > 0 else {
                continue
            }
            buffers[effect] = buffer

            if let index = groups.firstIndex(where: { $0.format.isEqual(buffer.format) }) {
                groupOfEffect[effect] = index
            } else {
                groups.append(VoiceGroup(format: buffer.format, count: voicesPerFormat))
                groupOfEffect[effect] = groups.count - 1
            }
        }
    }

    /// 声をエンジンにつないで動かす
    private func buildEngine() {
        for group in groups {
            for voice in group.voices {
                engine.attach(voice.node)
                engine.connect(voice.node, to: engine.mainMixerNode, format: group.format)
            }
        }
        engine.prepare()
        _ = ensureRunning()
    }

    /// エンジンが止まっていたら動かす（音の経路が変わった・割り込みのあとなど）。動いていれば true
    @discardableResult
    private func ensureRunning() -> Bool {
        guard isAppActive, !groups.isEmpty else { return false }
        if engine.isRunning { return true }
        do {
            try engine.start()
        } catch {
            return false
        }
        // 止まっていた間の声は状態があてにならないので、全部空にして動かし直す
        for group in groups {
            for voice in group.voices {
                voice.node.stop()
                voice.node.play()
                voice.busyUntil = 0
            }
        }
        return true
    }

    private func observeAudioSystem() {
        let center = NotificationCenter.default

        // イヤホンの抜き差しなどで音の経路が変わるとエンジンが止まるので、すぐ動かし直す
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange,
                                            object: nil, queue: .main) { [weak self] note in
            guard let self, (note.object as? AVAudioEngine) === self.engine else { return }
            self.ensureRunning()
        })

        // 電話などの割り込みが終わったら動かし直す
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.ensureRunning()
        })

        // 音のシステムそのものが作り直されたら、エンジンも作り直す
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            self?.rebuildEngine()
        })
    }

    private func rebuildEngine() {
        engine.stop()
        engine = AVAudioEngine()
        let formats = groups.map(\.format)
        groups = formats.map { VoiceGroup(format: $0, count: voicesPerFormat) }
        configureSession()
        buildEngine()
    }
}
