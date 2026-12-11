import CoreGraphics
import Foundation

/// ゲームの進行状態を SwiftUI と GameView の間で共有する
final class GameController: ObservableObject {
    /// 画面中央に大きく出す知らせ
    enum Banner: Equatable {
        case goal(player1Scored: Bool)
        case suddenDeath
        case timeUp
    }

    /// 試合開始のカウントダウン（3・2・1 → GO!）の経過秒数。カウントダウン中だけ値が入る。
    /// 毎フレーム変わるので、カウントダウンの表示だけが見る別のオブジェクトに分けている
    final class CountdownClock: ObservableObject {
        @Published fileprivate(set) var elapsed: Double? = 0
    }

    private enum Phase {
        case ready
        case countdown  // 試合開始のカウントダウン中（マレットだけ動かせる）
        case playing
        case goal       // ゴール後の演出中（GOAL! → スロー再生）
        case finished
    }

    @Published private(set) var score1 = 0
    @Published private(set) var score2 = 0
    @Published private(set) var isPaused = false
    /// 時間制の残り秒数。先取点の試合なら nil
    @Published private(set) var remainingSeconds: Int?
    @Published private(set) var isSuddenDeath = false
    @Published private(set) var banner: Banner?
    @Published private(set) var isReplaying = false
    /// 増えるたびに画面が揺れる。強さは shakeStrength（0〜1）
    @Published private(set) var shakeCount = 0
    @Published private(set) var shakeStrength: CGFloat = 0

    let engine: GameEngine

    /// 試合終了時に呼ばれる（スコア1, スコア2）
    var onFinish: ((Int, Int) -> Void)?

    private var phase = Phase.ready

    // MARK: ゴール後の演出

    /// GOAL! を見せる時間（盤面はゴールの瞬間で止める）
    static let goalBannerDuration: Double = 0.9
    /// スロー再生するゴール直前の長さ（フレーム数。54 = 0.9 秒）
    static let replayFrameCount = 54
    /// スロー再生の遅さ（2.5 倍の時間をかけて再生）
    static let replaySlowdown: Double = 2.5
    /// 再生し終わってから再開するまでの間
    static let replayHold: Double = 0.3

    // MARK: 試合開始のカウントダウン

    /// 順に出す数字と、1 つを出しておく時間
    static let countdownNumbers = [3, 2, 1]
    static let countdownStep: Double = 0.8
    /// GO! を出す時刻（カウントダウン開始から）。同時にパックが中央に現れる
    static var goTime: Double { Double(countdownNumbers.count) * countdownStep }
    /// GO! からパックを送り出すまでの間（GO! の文字が消えきってから動かす）
    static let launchDelay: Double = 0.8

    let countdown = CountdownClock()
    /// 最初にパックを送り出す向き。カウントダウン中に矢印で知らせる
    let firstServeTowardBottom = Bool.random()

    private(set) var replayFrames: [GameEngine.Snapshot] = []
    private var goalElapsed: Double = 0

    private var goalSequenceDuration: Double {
        Self.goalBannerDuration
            + Double(replayFrames.count) * GameEngine.timeStep * Self.replaySlowdown
            + Self.replayHold
    }

    /// 盤面を進めるか（カウントダウン中はマレットだけ動き、パックは中央で止まっている）
    var isRunning: Bool { (phase == .playing || phase == .countdown) && !isPaused }
    var isInCountdown: Bool { phase == .countdown }
    var isInGoalSequence: Bool { phase == .goal }

    init(cpu: CPUDifficulty? = nil, rules: MatchRules = MatchRules()) {
        engine = GameEngine(cpu: cpu, rules: rules)
        remainingSeconds = engine.remainingSeconds

        engine.onWallBounce = { SoundPlayer.shared.play(.wallBounce) }
        engine.onMalletHit = { [weak self] speed, radius in
            SoundPlayer.shared.play(Self.hitSound(malletRadius: radius))
            // 小さいマレットでの速いショット（普段の大きさで打った速さより上）だけ揺らす
            let strength = (speed - 20 * Board.unit) / (5 * Board.unit)
            if strength > 0.1 {
                self?.shake(min(strength, 1))
            }
        }
        engine.onGoal = { [weak self] s1, s2, topGoal in
            self?.handleGoal(score1: s1, score2: s2, player1Scored: !topGoal)
        }
        engine.onClockTick = { [weak self] seconds in
            self?.remainingSeconds = seconds
        }
        engine.onTimeUp = { [weak self] in
            self?.handleTimeUp()
        }
    }

    /// 画面が出たら呼ぶ：カウントダウンを始める
    func start() {
        guard phase == .ready else { return }
        phase = .countdown
        countdown.elapsed = 0
        SoundPlayer.shared.play(.countdown)
    }

    /// カウントダウン中に GameView から毎フレーム呼ぶ（一時停止中は呼ばない）
    func advanceCountdown(by dt: Double) {
        guard phase == .countdown, let before = countdown.elapsed else { return }
        let now = before + dt
        countdown.elapsed = now

        // 次の数字・GO! に変わった瞬間に音を鳴らす
        let count = Self.countdownNumbers.count
        let stepBefore = Int(before / Self.countdownStep)
        let stepNow = Int(now / Self.countdownStep)
        if stepNow > stepBefore && stepNow <= count {
            SoundPlayer.shared.play(stepNow < count ? .countdown : .go)
        }

        if now >= Self.goTime + Self.launchDelay {
            countdown.elapsed = nil
            phase = .playing
            engine.start(towardBottom: firstServeTowardBottom)
        }
    }

    func step() {
        engine.step()
    }

    func pause() {
        guard phase != .finished else { return }
        isPaused = true
    }

    func resume() {
        isPaused = false
    }

    // MARK: - ゴール

    private func handleGoal(score1 s1: Int, score2 s2: Int, player1Scored: Bool) {
        SoundPlayer.shared.play(.point)
        score1 = s1
        score2 = s2
        banner = .goal(player1Scored: player1Scored)
        replayFrames = Array(engine.recentFrames.suffix(Self.replayFrameCount))
        goalElapsed = 0
        phase = .goal
        shake(0.6)
    }

    /// ゴール演出中に GameView から毎フレーム呼ぶ（一時停止中は呼ばない）
    func advanceGoalSequence(by dt: Double) {
        guard phase == .goal else { return }
        goalElapsed += dt

        let replaying = goalElapsed >= Self.goalBannerDuration
        if replaying && !isReplaying {
            isReplaying = true
            banner = nil
        }
        if goalElapsed >= goalSequenceDuration {
            finishGoalSequence()
        }
    }

    /// ゴール演出中に画面に触れたら、スロー再生を飛ばす
    func skipReplay() {
        guard phase == .goal, goalElapsed > 0.3 else { return }
        goalElapsed = goalSequenceDuration
    }

    /// 表示するフレームまでの盤面（古い順・最後が表示するフレーム）。
    /// ゴール演出中は GOAL! の間はゴールの瞬間、そのあとはスロー再生の位置
    var displayedFrames: ArraySlice<GameEngine.Snapshot> {
        guard phase == .goal, !replayFrames.isEmpty else { return engine.recentFrames[...] }
        let last = replayFrames.count - 1
        let index: Int
        if goalElapsed < Self.goalBannerDuration {
            index = last
        } else {
            let t = (goalElapsed - Self.goalBannerDuration) / (GameEngine.timeStep * Self.replaySlowdown)
            index = min(Int(t), last)
        }
        return replayFrames[...index]
    }

    private func finishGoalSequence() {
        isReplaying = false
        banner = nil
        replayFrames = []
        if engine.isOver {
            finish(after: 0.3)
        } else {
            phase = .playing
            engine.serve()
        }
    }

    // MARK: - 時間切れ

    private func handleTimeUp() {
        SoundPlayer.shared.play(.point)
        if engine.isOver {
            banner = .timeUp
            finish(after: 1.5)
        } else {
            isSuddenDeath = true
            banner = .suddenDeath
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
                if self?.banner == .suddenDeath {
                    self?.banner = nil
                }
            }
        }
    }

    // MARK: -

    private func finish(after delay: Double) {
        phase = .finished
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.onFinish?(self.engine.score1, self.engine.score2)
        }
    }

    /// マレットの大きさで打球音を変える：最小・最大・それ以外
    static func hitSound(malletRadius r: CGFloat) -> SoundPlayer.Effect {
        // ピンチの端で止めた大きさを「最小」「最大」とみなす（小数の誤差ぶんの余裕）
        let tolerance = 0.5 * Board.unit
        if r <= GameEngine.minMalletRadius + tolerance { return .smallMalletHit }
        if r >= GameEngine.maxMalletRadius - tolerance { return .bigMalletHit }
        return .middleMalletHit
    }

    private func shake(_ strength: CGFloat) {
        shakeStrength = strength
        shakeCount += 1
    }
}
