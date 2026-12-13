import AVFoundation

/// 効果音（Android 版の SoundPool に相当）。
/// 同じ音を重ねて鳴らせるよう、効果音ごとに複数のプレイヤーを用意して順番に使う。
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
        case intro = "intro_sound"                  // 対戦カード（対戦画面の前の 3.15 秒）
        case overtime = "overtime_sound"            // 時間切れで同点 → OVERTIME
        case timeUp = "timeup_sound"                // 時間切れで決着 → TIME UP
        case titleHit = "title_hit_sound"           // タイトル画面：ロゴが叩きつけられる
        case whoosh = "whoosh_sound"                // 帯が差し込む・飛び去る（タイトル・結果画面）
        case win = "win_sound"                      // 結果画面：WIN が飛び出す
        case resultScore = "score_pop_sound"        // 結果画面：得点が出る
        case tick = "tick_sound"                    // 時間制の残り 5 秒から 1 秒ごとの「ピッ」
        case matchPoint = "matchpoint_sound"        // 先取点で「あと 1 点」になった（MATCH POINT）
    }

    private let voicesPerEffect = 4
    private var pools: [Effect: [AVAudioPlayer]] = [:]
    private var nextIndex: [Effect: Int] = [:]
    private var isPrepared = false

    private init() {}

    func prepare() {
        guard !isPrepared else { return }
        isPrepared = true

        // 他のアプリの音楽を止めず、消音スイッチにも従う
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)

        for effect in Effect.allCases {
            let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "mp3")
                ?? Bundle.main.url(forResource: effect.rawValue, withExtension: "wav")
            guard let url else {
                continue
            }
            pools[effect] = (0..<voicesPerEffect).compactMap { _ in
                let player = try? AVAudioPlayer(contentsOf: url)
                player?.prepareToPlay()
                return player
            }
        }
    }

    func play(_ effect: Effect) {
        guard let pool = pools[effect], !pool.isEmpty else { return }
        let index = nextIndex[effect, default: 0]
        let player = pool[index]
        player.currentTime = 0
        player.play()
        nextIndex[effect] = (index + 1) % pool.count
    }
}
