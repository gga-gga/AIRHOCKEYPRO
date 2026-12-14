import CoreGraphics
import Foundation

/// チュートリアルの進行（iOS 版で追加）。実際の盤面（GameController の練習）で、やることを 1 つずつ出し、
/// できたら次へ進める。相手のマレットはなく、パックはここが置く。
///
/// 1. 動かす：2 本指を置くと真ん中にマレットが来る。目印の輪 3 つへ順に運ぶ
/// 2. 大きさ：指を広げると大きく、狭めると小さく。いちばん大きく・いちばん小さくする
/// 3. 打つ：止まっているパックを打って相手のゴールへ → 小さくして速い球で決める
///    （当てる速さは関係なく、マレットが小さいほど球が速い。打つたびに SLOW・NORMAL・FAST を出す）
/// 4. 守る：向かってくるパックを 3 回はじき返す（大きいと守りやすい）
/// 5. 中断：中断ボタンを長押し → 中断画面の RESUME
/// 6. ルール：先取点・時間制・DEUCE（読むだけ）
final class TutorialController: ObservableObject {
    enum Step: Int, CaseIterable {
        case move, resize, shoot, defend, pause, rules, finish

        /// 見出しに出す番号（1〜6）。終わりの札は nil
        var number: Int? { self == .finish ? nil : rawValue + 1 }
        static let count = 6
    }

    /// 打つステップの 2 段目（小さくして速い球で決める）に入ったか
    @Published private(set) var isSmashStage = false
    @Published private(set) var step = Step.move
    /// 動かすステップで、いま目指している輪（0〜2）
    @Published private(set) var targetIndex = 0
    /// 大きさのステップで、いちばん大きく・小さくできたか
    @Published private(set) var reachedMax = false
    @Published private(set) var reachedMin = false
    /// 動かすステップで、最後に輪に入った時刻（入った輪の印をはずませる）
    @Published private(set) var targetReachedAt: Date?
    /// 守るステップで、はじき返した回数
    @Published private(set) var saves = 0
    /// 打つステップで打った球の速さ（打った場所に短く出す）
    @Published private(set) var hitTag: HitTag?
    /// できた瞬間（「CLEAR」の印を出す）。次のステップに移ったら nil
    @Published private(set) var clearedAt: Date?
    /// 盤面の真ん中に短く出す一言（「おしい！」など）と、その時刻
    @Published private(set) var toast: (text: String, at: Date)?
    /// 下の人がいま指を置いているか（置いている間は手のお手本を消す）
    @Published private(set) var isTouching = false

    let game: GameController

    /// 打った球の速さの札
    struct HitTag {
        enum Level { case slow, normal, fast }
        let level: Level
        /// 打った場所（盤面座標）
        let point: CGPoint
        let at: Date
    }

    /// 動かすステップの目印の輪（盤面座標）
    static let targets = [CGPoint(x: 300, y: 940), CGPoint(x: 600, y: 800), CGPoint(x: 450, y: 960)]
    /// 輪に入ったとみなす、マレットの中心からの距離
    static let targetReach: CGFloat = 34
    /// 守るステップで何回はじき返せばよいか
    static let savesNeeded = 3
    /// 速い球とみなすマレットの半径（これ以下で打つ。いちばん小さい 20 と、ふつうの 25 の間）
    static let smashRadius: CGFloat = 22 * Board.unit
    /// できてから次のステップへ移るまで
    static let clearHold = 1.3

    /// 打ってからこの秒数たってもゴールに入らなければ、パックを置き直す
    private static let shotTimeout = 7.0
    private var shotStartedAt: Date?
    /// 最後に下のマレットで打ったときの半径
    private var lastHitRadius: CGFloat = GameEngine.initialMalletRadius
    /// 次のパックを置く予定（ゴールのあと・はじき返したあとの間）
    private var pendingPlacement: DispatchWorkItem?

    init() {
        game = GameController(practice: true)
        game.onStep = { [weak self] in self?.update() }
        game.onPracticeGoal = { [weak self] top in self?.handleGoal(top: top) }
        game.onPracticeHit = { [weak self] speed, radius in self?.handleHit(speed: speed, radius: radius) }
    }

    /// 画面が出たら呼ぶ
    func start() {
        game.startPractice()
        enter(.move)
    }

    // MARK: - ステップ

    private func enter(_ next: Step) {
        pendingPlacement?.cancel()
        step = next
        clearedAt = nil
        toast = nil
        isSmashStage = false
        targetIndex = 0
        reachedMax = false
        reachedMin = false
        saves = 0
        targetReachedAt = nil
        hitTag = nil
        shotStartedAt = nil
        game.engine.removePuck()

        switch next {
        case .shoot: placeShotPuck()
        case .defend: launchDefendPuck(after: 0.6)
        default: break
        }
    }

    /// できた。印を出して、少しあとに次へ
    private func clear() {
        guard clearedAt == nil else { return }
        clearedAt = Date()
        SoundPlayer.shared.play(.win)
        pendingPlacement?.cancel()
        let current = step
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.clearHold) { [weak self] in
            guard let self, self.step == current, let next = Step(rawValue: current.rawValue + 1) else { return }
            self.enter(next)
        }
    }

    /// ルールの札の NEXT
    func finishRules() {
        guard step == .rules else { return }
        enter(.finish)
    }

    /// もう一度最初から
    func restart() {
        enter(.move)
    }

    /// 中断画面の RESUME（中断のステップならできたことにする）
    func resumeFromPause() {
        game.resume()
        if step == .pause { clear() }
    }

    // MARK: - 毎フレーム

    private func update() {
        let engine = game.engine
        let touching = engine.bottomFingerCount > 0
        if touching != isTouching { isTouching = touching }
        guard clearedAt == nil else { return }

        let mallet = engine.snapshot.blue
        switch step {
        case .move:
            let target = Self.targets[targetIndex]
            if hypot(mallet.position.x - target.x, mallet.position.y - target.y) < Self.targetReach {
                targetReachedAt = Date()
                if targetIndex == Self.targets.count - 1 {
                    clear()
                } else {
                    targetIndex += 1
                    SoundPlayer.shared.play(.resultScore)
                }
            }
        case .resize:
            let tolerance = 0.5 * Board.unit
            if !reachedMax && mallet.radius >= GameEngine.maxMalletRadius - tolerance {
                reachedMax = true
                SoundPlayer.shared.play(.resultScore)
            }
            if !reachedMin && mallet.radius <= GameEngine.minMalletRadius + tolerance {
                reachedMin = true
                SoundPlayer.shared.play(.resultScore)
            }
            if reachedMax && reachedMin { clear() }
        case .shoot:
            if let started = shotStartedAt, Date().timeIntervalSince(started) > Self.shotTimeout {
                say("パックを置き直すよ")
                placeShotPuck(after: 0.4)
            }
        default:
            break
        }
    }

    // MARK: - 打つ

    /// 下の陣地の真ん中あたりにパックを止めて置く（マレットに重ならない側へ）
    private func placeShotPuck(after delay: Double = 0) {
        shotStartedAt = nil
        game.engine.removePuck()
        schedule(after: delay) { [weak self] in
            guard let self else { return }
            let mallet = self.game.engine.snapshot.blue
            var point = CGPoint(x: Board.center.x, y: 770)
            let room = mallet.radius + GameEngine.puckRadius + 30
            if hypot(mallet.position.x - point.x, mallet.position.y - point.y) < room {
                point.x = mallet.position.x < Board.center.x ? 600 : 300
            }
            self.game.engine.placePuck(at: point, velocity: .zero)
        }
    }

    // MARK: - 守る

    /// 上からパックを下のゴールへ向けてゆっくり送る
    private func launchDefendPuck(after delay: Double) {
        game.engine.removePuck()
        schedule(after: delay) { [weak self] in
            guard let self else { return }
            let start = CGPoint(x: CGFloat.random(in: 330...570), y: 340)
            let aim = CGPoint(x: CGFloat.random(in: (Board.goalLeft + 30)...(Board.goalRight - 30)), y: Board.wallBottom)
            let dx = aim.x - start.x, dy = aim.y - start.y, d = hypot(dx, dy)
            let speed = 7 * Board.unit
            self.game.engine.placePuck(at: start, velocity: CGVector(dx: dx / d * speed, dy: dy / d * speed))
        }
    }

    // MARK: - 打った・ゴール

    private func handleHit(speed: CGFloat, radius: CGFloat) {
        lastHitRadius = radius
        switch step {
        case .shoot:
            if shotStartedAt == nil { shotStartedAt = Date() }
            // 球の速さはマレットの大きさだけで決まる（ふつうの 25 で 20、いちばん小さい 20 で 25、いちばん大きい 50 で 10）
            let level: HitTag.Level = speed >= 22 * Board.unit ? .fast : speed <= 12 * Board.unit ? .slow : .normal
            hitTag = HitTag(level: level, point: game.engine.snapshot.puck, at: Date())
        case .defend:
            guard clearedAt == nil, pendingPlacement == nil else { return }
            saves += 1
            if saves >= Self.savesNeeded {
                clear()
            } else {
                say("ナイス！")
                launchDefendPuck(after: 0.9)
            }
        default:
            break
        }
    }

    private func handleGoal(top: Bool) {
        guard clearedAt == nil else { return }
        switch step {
        case .shoot:
            if !top {
                say("自分のゴールに入った！")
                placeShotPuck(after: 0.8)
            } else if !isSmashStage {
                // 1 段目：決めたら、小さくして速い球の段へ
                say("ゴール！ 次は速い球で")
                SoundPlayer.shared.play(.resultScore)
                isSmashStage = true
                placeShotPuck(after: 0.9)
            } else if lastHitRadius <= Self.smashRadius {
                clear()
            } else {
                say("おしい！ もっと小さくして打とう")
                placeShotPuck(after: 0.9)
            }
        case .defend:
            if !top {
                say("おしい！")
                launchDefendPuck(after: 0.9)
            }
        default:
            break
        }
    }

    // MARK: -

    private func say(_ text: String) {
        toast = (text, Date())
    }

    /// 少しあとにパックを置く（その間に別のステップへ移ったら取りやめる）
    private func schedule(after delay: Double, _ work: @escaping () -> Void) {
        pendingPlacement?.cancel()
        let current = step
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.step == current else { return }
            self.pendingPlacement = nil
            work()
        }
        pendingPlacement = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }
}
