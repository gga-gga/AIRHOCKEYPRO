import AVFoundation

/// BGM（iOS 版で追加。曲は Tools/make_bgm.py で合成し、Resources/Music に置く）。
///
/// - 画面ごとに曲を切り替える。同じ曲なら止めずに流し続ける（初期画面 ↔ 履歴画面）
/// - 曲はつなぎ目なくくり返す。切り替えは短くフェードする
/// - 対戦の曲には「緊張の層」（残り 10 秒・延長戦）を同じ速さで重ねておき、音量だけで出し入れする
/// - ゴールの演出中は音量を下げる。試合の一時停止・アプリが裏に回ったときは止め、戻ったら続きから
/// - 音の設定は効果音と同じ（他のアプリの音楽を止めず、消音スイッチに従う）
final class BGMPlayer {
    static let shared = BGMPlayer()

    /// rawValue は Resources/Music の曲のファイル名（m4a があれば m4a、なければ wav）
    enum Track: String {
        case title = "title_bgm"     // タイトル
        case menu = "menu_bgm"       // HOME・履歴
        case ready = "ready_bgm"     // 2 人対戦の準備
        case play = "play_bgm"       // 対戦
        case result = "result_bgm"   // 結果
    }

    /// 対戦の曲に重ねる緊張の層（対戦の曲と同じ長さ・速さ）
    private static let tensionName = "play_tension_bgm"

    /// BGM 全体の音量（効果音を邪魔しないよう控えめ）
    private let volume: Float = 0.6
    /// ゴールの演出中に下げる割合
    private let duckRatio: Float = 0.4

    private var players: [String: AVAudioPlayer] = [:]
    private(set) var current: Track?
    private var isTensionOn = false
    private var isDucked = false
    /// 試合の一時停止で止めているか
    private var isPausedByGame = false
    /// アプリが裏に回って止めているか
    private var isPausedByBackground = false

    private init() {}

    // MARK: - 切り替え

    /// 曲を切り替える。同じ曲が流れていれば何もしない
    func play(_ track: Track, fadeIn: TimeInterval = 0.4) {
        guard track != current else { return }
        stop(fade: 0.3)
        current = track
        isTensionOn = false
        isDucked = false
        isPausedByGame = false

        guard let main = player(track.rawValue) else { return }
        let start = main.deviceCurrentTime + 0.05
        main.currentTime = 0
        main.volume = 0
        main.play(atTime: start)
        main.setVolume(volume, fadeDuration: fadeIn)
        // 緊張の層は対戦の曲と同時に鳴らし始め、音量 0 で待たせる（出すときにずれないように）
        if track == .play, let tension = player(Self.tensionName) {
            tension.currentTime = 0
            tension.volume = 0
            tension.play(atTime: start)
        }
    }

    /// 曲を止める（fade 秒で消す）
    func stop(fade: TimeInterval = 0.3) {
        let names = activeNames
        current = nil
        isTensionOn = false
        isDucked = false
        isPausedByGame = false
        for name in names {
            guard let p = players[name] else { continue }
            guard p.isPlaying, fade > 0 else {
                p.stop()
                continue
            }
            p.setVolume(0, fadeDuration: fade)
            DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.05) { [weak self] in
                // 消えるまでのあいだに同じ曲がまた始まっていたら止めない
                guard let self, !self.activeNames.contains(name) else { return }
                p.stop()
            }
        }
    }

    // MARK: - 対戦中

    /// 緊張の層を出す・消す（残り 10 秒・延長戦）
    func setTension(_ on: Bool) {
        guard current == .play, on != isTensionOn else { return }
        isTensionOn = on
        players[Self.tensionName]?.setVolume(tensionVolume, fadeDuration: on ? 0.8 : 0.4)
    }

    /// ゴールの演出中は音量を下げる
    func setDucked(_ on: Bool) {
        guard current != nil, on != isDucked else { return }
        isDucked = on
        let fade: TimeInterval = on ? 0.15 : 0.5
        if let current { players[current.rawValue]?.setVolume(mainVolume, fadeDuration: fade) }
        if current == .play { players[Self.tensionName]?.setVolume(tensionVolume, fadeDuration: fade) }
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

    // MARK: - 下ごしらえ

    private var mainVolume: Float { volume * (isDucked ? duckRatio : 1) }
    private var tensionVolume: Float { isTensionOn ? mainVolume : 0 }

    /// いま鳴らしている（はずの）ファイル
    private var activeNames: [String] {
        guard let current else { return [] }
        return current == .play ? [current.rawValue, Self.tensionName] : [current.rawValue]
    }

    /// どちらかの理由で止めるべきなら止め、どちらもなければ続きから鳴らす（重ねた層もそろえて）
    private func applyPause() {
        let ps = activeNames.compactMap { players[$0] }
        guard let first = ps.first else { return }
        if isPausedByGame || isPausedByBackground {
            ps.forEach { $0.pause() }
        } else {
            let start = first.deviceCurrentTime + 0.05
            let position = first.currentTime
            for p in ps {
                p.currentTime = position
                p.play(atTime: start)
            }
        }
    }

    private func player(_ name: String) -> AVAudioPlayer? {
        if let p = players[name] { return p }
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a")
                ?? Bundle.main.url(forResource: name, withExtension: "wav"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.numberOfLoops = -1
        p.prepareToPlay()
        players[name] = p
        return p
    }
}
