import AVFoundation

/// 効果音（Android 版の SoundPool に相当）。
/// 同じ音を重ねて鳴らせるよう、効果音ごとに複数のプレイヤーを用意して順番に使う。
final class SoundPlayer {
    static let shared = SoundPlayer()

    enum Effect: String, CaseIterable {
        case wallBounce = "wall_bounce"
        case malletBounce = "mallet_bounce"
        case point = "point_sound"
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
            guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "mp3") else {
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
