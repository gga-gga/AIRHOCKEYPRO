import Foundation

/// ゲームの進行状態を SwiftUI と GameView の間で共有する
final class GameController: ObservableObject {
    @Published private(set) var score1 = 0
    @Published private(set) var score2 = 0
    @Published private(set) var isPaused = false

    let engine: GameEngine

    /// 試合終了時に呼ばれる（スコア1, スコア2）
    var onFinish: ((Int, Int) -> Void)?

    private var isStarted = false
    private var isFinished = false

    var isRunning: Bool { isStarted && !isPaused && !isFinished }

    init(cpu: CPUDifficulty? = nil) {
        engine = GameEngine(cpu: cpu)
        engine.onWallBounce = { SoundPlayer.shared.play(.wallBounce) }
        engine.onMalletHit = { SoundPlayer.shared.play(.malletBounce) }
        engine.onGoal = { [weak self] s1, s2 in
            SoundPlayer.shared.play(.point)
            self?.score1 = s1
            self?.score2 = s2
        }
        engine.onGameOver = { [weak self] s1, s2 in
            self?.isFinished = true
            // 最後の得点を少し見せてから結果画面へ
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                self?.onFinish?(s1, s2)
            }
        }
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        engine.start()
    }

    func step() {
        engine.step()
    }

    func pause() {
        guard !isFinished else { return }
        isPaused = true
    }

    func resume() {
        isPaused = false
    }
}
