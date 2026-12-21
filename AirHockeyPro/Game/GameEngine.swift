import CoreGraphics
import Foundation

/// ゲームロジック（Android 版 GameView の update / onTouchEvent / 当たり判定 / ゴール判定）。
/// 描画とは独立しており、座標はすべて盤面座標（Board 参照）。
/// 1 回の step() が Android 版の 1 フレーム（60fps）に相当する。
final class GameEngine {
    static let timeStep: Double = 1.0 / 60.0

    // MARK: - 調整値
    // Android 版の px 値の 1/2 に、フィールドの大きさの比（Board.unit）を掛けたもの。
    // 盤面に対する大きさ・速さの割合は Android 版と同じになる。

    static let puckRadius: CGFloat = 10 * Board.unit            // 20px
    static let initialMalletRadius: CGFloat = 25 * Board.unit   // 50px
    static let minMalletRadius: CGFloat = 20 * Board.unit       // 40px
    static let maxMalletRadius: CGFloat = 50 * Board.unit       // 100px

    static let resetPuckSpeed: CGFloat = 2.5 * Board.unit       // 5px / frame
    static let normalPuckSpeed: CGFloat = 10 * Board.unit       // 20px / frame
    static let minPuckSpeed: CGFloat = 5 * Board.unit           // 10px / frame
    static let maxPuckSpeed: CGFloat = 35 * Board.unit          // 70px / frame

    /// true: Android 版と同じく 2 本指でマレットを操作（中点で移動・ピンチで大きさ変更）。
    /// false にすると 1 本指でも移動できる（2 本指ならピンチも可）。
    static let requiresTwoFingers = true

    // MARK: - 状態

    struct Mallet {
        var position: CGPoint
        var radius: CGFloat
    }

    /// 1 フレームぶんの盤面（パックの軌跡とゴールのスロー再生に使う）
    struct Snapshot {
        let puck: CGPoint
        let red: Mallet
        let blue: Mallet
        /// 最後にパックを打ったのが上（赤）なら true、下（青）なら false、まだなら nil
        let lastHitTop: Bool?
    }

    /// 覚えておく直近のフレーム数（1.5 秒ぶん）
    static let snapshotCapacity = 90

    private struct TrackedTouch {
        let id: ObjectIdentifier
        var point: CGPoint
    }

    /// プレイヤー 1 人ぶんの指の状態（最大 2 本）
    private struct Control {
        var first: TrackedTouch?
        var second: TrackedTouch?
        var lastPinchDistance: CGFloat?
    }

    private(set) var red: Mallet    // プレイヤー1（上）
    private(set) var blue: Mallet   // プレイヤー2（下）
    private(set) var puck = Board.center
    private var velocity = CGVector.zero
    private var isPuckMoving = false

    private(set) var score1 = 0
    private(set) var score2 = 0
    private(set) var isOver = false

    let rules: MatchRules
    /// 時間制で、パックが動いていたフレーム数（ゴール後の演出中は進まない）
    private var elapsedFrames = 0
    /// 時間制で時間切れのとき同点だった：次の 1 点で勝ち
    private(set) var isSuddenDeath = false
    private var nextServeTowardBottom = false

    /// 直近のフレーム（古い順）
    private(set) var recentFrames: [Snapshot] = []
    private var lastHitTop: Bool?

    /// 今の盤面
    /// パックの速度（中断の予約で「自分のゴールへ向かっているか」を見る）
    var puckVelocity: CGVector { isPuckMoving ? velocity : .zero }

    var snapshot: Snapshot {
        Snapshot(puck: puck, red: red, blue: blue, lastHitTop: lastHitTop)
    }

    /// 時間制の残り秒数（切り上げ）。先取点の試合なら nil
    var remainingSeconds: Int? {
        guard let limit = rules.timeLimit else { return nil }
        let framesLeft = max(0, limit * 60 - elapsedFrames)
        return (framesLeft + 59) / 60
    }

    private var player1 = Control()
    private var player2 = Control()

    private var redWasTouching = false
    private var blueWasTouching = false

    /// このフレームでパックが壁（ゴールの外の上下の壁・丸い角も）に当たったか
    private var wallTouchedInStep = false
    /// このフレームでパックが壁に当たった場所（壁の上の点。衝突の輪を出す位置）
    private var wallHitPoint = CGPoint.zero
    /// 前のフレームで壁に当たっていたか（マレットで壁に押しつけている間は音を鳴らし直さない）
    private var wallWasTouching = false
    /// 壁の音を次に鳴らせるまでのフレーム数
    private var wallSoundCooldown = 0
    /// 壁の音どうしの最短の間隔（フレーム。3 = 0.05 秒）
    static let wallSoundInterval = 3

    /// CPU 対戦のときは上側（赤）を CPU が動かす。nil なら 2 人対戦
    private var cpu: CPUPlayer?
    var isCPUMatch: Bool { cpu != nil }
    /// false なら上（赤）のマレットはいない（チュートリアル。盤の外に置いたまま動かさず、パックにも当たらない）
    private(set) var hasOpponent = true

    /// 盤の外（画面に映らない場所）。チュートリアルで使わないマレット・パックを置いておく
    static let offBoard = CGPoint(x: Board.center.x, y: -3000)

    // MARK: - イベント

    /// パックが壁で跳ね返った（当たった場所, パックの速さ）。1 フレームに 1 回まで、壁に当たり始めたときだけ知らせる
    /// （マレットで壁に押しつけて当たり続けても連打しない）
    var onWallBounce: ((_ point: CGPoint, _ speed: CGFloat) -> Void)?
    /// マレットがパックを打った（打ち返した速さ, 打ったマレットの半径, 当たった場所, 上（赤）のマレットなら true）
    var onMalletHit: ((_ speed: CGFloat, _ malletRadius: CGFloat, _ point: CGPoint, _ top: Bool) -> Void)?
    /// ゴールが決まった。パックは止まるので、演出のあと serve() で再開する。
    /// topGoal は上のゴール（赤側）に入ったとき true ＝ プレイヤー2 の得点。試合が決まったかは isOver
    var onGoal: ((_ score1: Int, _ score2: Int, _ topGoal: Bool) -> Void)?
    /// vanishesAtWall のパックが壁・ゴールに触れる直前に消えた
    var onPuckVanished: (() -> Void)?
    /// true なら、パックは壁・ゴールに触れる直前に消える（跳ね返らず、ゴールにもならない）。
    /// チュートリアルで打ち返したパックに使う。パックを置き直す・片づけると false に戻る
    var vanishesAtWall = false
    /// 時間制の残り秒数が変わった
    var onClockTick: ((_ remainingSeconds: Int) -> Void)?
    /// 時間切れ。点差があれば試合終了（isOver）、同点なら延長戦（isSuddenDeath）
    var onTimeUp: (() -> Void)?

    init(cpu difficulty: CPUDifficulty? = nil, rules: MatchRules = MatchRules()) {
        self.rules = rules
        cpu = difficulty.map { CPUPlayer(difficulty: $0) }
        let centerX = (Board.wallLeft + Board.wallRight) / 2
        red = Mallet(position: CGPoint(x: centerX, y: (Board.wallTop + Board.midY) / 2),
                     radius: Self.initialMalletRadius)
        blue = Mallet(position: CGPoint(x: centerX, y: (Board.midY + Board.wallBottom) / 2),
                      radius: Self.initialMalletRadius)
    }

    /// ゲーム開始：中央からパックを送り出す（向きはカウントダウン中に矢印で知らせたもの）
    func start(towardBottom: Bool) {
        resetPuck(towardBottom: towardBottom)
    }

    /// ゴール後の演出が終わったら呼ぶ：失点した側へゆっくり送り出す
    func serve() {
        guard !isOver, !isPuckMoving else { return }
        resetPuck(towardBottom: nextServeTowardBottom)
    }

    // MARK: - タッチ

    func touchBegan(id: ObjectIdentifier, at p: CGPoint) {
        guard !isTouchLocked else { return }
        if p.y < Board.midY - Board.inactiveZone {
            // CPU 対戦では上側は CPU が動かすので指は無視（チュートリアルでは上側にマレットがない）
            guard cpu == nil, hasOpponent else { return }
            assign(&player1, id: id, point: p)
        } else if p.y > Board.midY + Board.inactiveZone {
            assign(&player2, id: id, point: p)
        }
    }

    func touchMoved(id: ObjectIdentifier, to p: CGPoint) {
        move(&player1, id: id, point: p)
        move(&player2, id: id, point: p)
    }

    func touchEnded(id: ObjectIdentifier) {
        release(&player1, id: id)
        release(&player2, id: id)
    }

    private func assign(_ c: inout Control, id: ObjectIdentifier, point: CGPoint) {
        if c.first == nil {
            c.first = TrackedTouch(id: id, point: point)
        } else if c.second == nil {
            c.second = TrackedTouch(id: id, point: point)
        } else {
            return
        }
        // 2 本揃った時点の指の間隔を基準にする
        if let a = c.first?.point, let b = c.second?.point {
            c.lastPinchDistance = distance(a, b)
        }
    }

    private func move(_ c: inout Control, id: ObjectIdentifier, point: CGPoint) {
        if c.first?.id == id {
            c.first?.point = point
        } else if c.second?.id == id {
            c.second?.point = point
        }
    }

    private func release(_ c: inout Control, id: ObjectIdentifier) {
        if c.first?.id == id {
            c.first = nil
            c.lastPinchDistance = nil
        } else if c.second?.id == id {
            c.second = nil
            c.lastPinchDistance = nil
        }
    }

    // MARK: - 更新

    /// 1 フレーム進める。puckFrozen なら（中断からの再開を待つ間・MATCH POINT などの知らせが出ている間）マレットだけ動かし、パックと時計は止めておく
    func step(puckFrozen: Bool = false) {
        guard !isOver else { return }

        if !hasOpponent {
            // チュートリアル：上のマレットは盤の外に置いたまま
        } else if cpu != nil {
            red = cpu!.nextMove(mallet: red, puck: puck)
            keepInsideCorners(&red)
        } else {
            updateMallet(&red, control: &player1,
                         minY: Board.wallTop, maxY: Board.midY - Board.inactiveZone)
        }
        updateMallet(&blue, control: &player2,
                     minY: Board.midY + Board.inactiveZone, maxY: Board.wallBottom)

        if puckFrozen {
            // 止まっているパックにマレットを重ねて置き、再開の瞬間に好きな向きへ打ち出すことはできない
            if hasOpponent {
                pushOffPuck(&red, fallbackDY: -1, minY: Board.wallTop, maxY: Board.midY - Board.inactiveZone)
            }
            pushOffPuck(&blue, fallbackDY: 1, minY: Board.midY + Board.inactiveZone, maxY: Board.wallBottom)
            return
        }

        guard isPuckMoving else { return }
        if advanceClock() { return }

        // 高速時のすり抜けを防ぐため、1 フレームの移動を細かく分けて判定する
        let speed = hypot(velocity.dx, velocity.dy)
        let substeps = max(1, Int((speed / Self.puckRadius).rounded(.up)))
        var redTouching = false
        var blueTouching = false
        /// このフレームで触れ始めたマレット（半径は音の鳴らし分け、場所は衝突の輪に使う）
        var hit: (radius: CGFloat, point: CGPoint, top: Bool)?
        wallTouchedInStep = false

        for _ in 0..<substeps {
            puck.x += velocity.dx / CGFloat(substeps)
            puck.y += velocity.dy / CGFloat(substeps)

            if resolveWallsAndGoals() {
                redWasTouching = false
                blueWasTouching = false
                wallWasTouching = false
                return
            }

            if hasOpponent && collide(with: red, fallbackAngle: .pi / 2) {
                if !redTouching && !redWasTouching { hit = (red.radius, contactPoint(with: red), true) }
                redTouching = true
                lastHitTop = true
            }
            if collide(with: blue, fallbackAngle: -.pi / 2) {
                if !blueTouching && !blueWasTouching { hit = (blue.radius, contactPoint(with: blue), false) }
                blueTouching = true
                lastHitTop = false
            }
        }

        // 音などはフレームの計算が全部終わってから、1 フレームに 1 回だけ知らせる
        if wallSoundCooldown > 0 {
            wallSoundCooldown -= 1
        }
        if wallTouchedInStep && !wallWasTouching && wallSoundCooldown == 0 {
            wallSoundCooldown = Self.wallSoundInterval
            onWallBounce?(wallHitPoint, hypot(velocity.dx, velocity.dy))
        }
        wallWasTouching = wallTouchedInStep

        // 触れ始めた瞬間だけ知らせる（音・画面の揺れ・衝突の輪）
        if let hit {
            onMalletHit?(hypot(velocity.dx, velocity.dy), hit.radius, hit.point, hit.top)
        }
        redWasTouching = redTouching
        blueWasTouching = blueTouching
        record()
    }

    /// マレットが止まっているパックに重なっていたら、触れるだけの位置まで離す（自分の陣地と壁の内側に収める）
    private func pushOffPuck(_ m: inout Mallet, fallbackDY: CGFloat, minY: CGFloat, maxY: CGFloat) {
        let dx = m.position.x - puck.x, dy = m.position.y - puck.y
        let d = hypot(dx, dy)
        let minDist = m.radius + Self.puckRadius
        guard d < minDist else { return }
        let ux = d > 0 ? dx / d : 0, uy = d > 0 ? dy / d : fallbackDY
        let r = m.radius
        m.position.x = clamp(puck.x + ux * minDist, Board.wallLeft + r, Board.wallRight - r)
        m.position.y = clamp(puck.y + uy * minDist, minY + r, maxY - r)
    }

    /// 時間制の時計を 1 フレーム進める。時間切れで試合が終わったら true
    private func advanceClock() -> Bool {
        guard let limit = rules.timeLimit, !isSuddenDeath else { return false }
        let before = remainingSeconds
        elapsedFrames += 1
        if let now = remainingSeconds, now != before {
            onClockTick?(now)
        }
        guard elapsedFrames >= limit * 60 else { return false }

        if score1 != score2 {
            isOver = true
            isPuckMoving = false
            onTimeUp?()
            return true
        }
        isSuddenDeath = true
        onTimeUp?()
        return false
    }

    private func record() {
        recentFrames.append(snapshot)
        if recentFrames.count > Self.snapshotCapacity {
            recentFrames.removeFirst(recentFrames.count - Self.snapshotCapacity)
        }
    }

    private func updateMallet(_ m: inout Mallet, control c: inout Control, minY: CGFloat, maxY: CGFloat) {
        let target: CGPoint

        if let a = c.first?.point, let b = c.second?.point {
            target = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)

            // ピンチでマレットの大きさを変える
            let current = distance(a, b)
            if let last = c.lastPinchDistance, last > 0 {
                m.radius = clamp(m.radius * current / last, Self.minMalletRadius, Self.maxMalletRadius)
            }
            c.lastPinchDistance = current
        } else if !Self.requiresTwoFingers, let a = (c.first ?? c.second)?.point {
            target = a
        } else {
            return
        }

        let r = m.radius
        m.position.x = clamp(target.x, Board.wallLeft + r, Board.wallRight - r)
        m.position.y = clamp(target.y, minY + r, maxY - r)
        keepInsideCorners(&m)
    }

    /// マレットが盤の丸い角から外へはみ出さないようにする
    private func keepInsideCorners(_ m: inout Mallet) {
        if let o = Board.cornerOverflow(of: m.position, radius: m.radius) {
            m.position = o.point
        }
    }

    /// 壁での反射とゴール判定。ゴールが決まったら true
    private func resolveWallsAndGoals() -> Bool {
        let r = Self.puckRadius

        if vanishesAtWall {
            let touches = puck.x - r < Board.wallLeft || puck.x + r > Board.wallRight
                || puck.y - r < Board.wallTop || puck.y + r > Board.wallBottom
                || Board.cornerOverflow(of: puck, radius: r) != nil
            if touches {
                // 触れた位置は描かずに消す（前のフレームが、触れる直前の最後の姿になる）
                removePuck()
                onPuckVanished?()
                return true
            }
        }

        if puck.x - r < Board.wallLeft {
            puck.x = Board.wallLeft + r
            velocity.dx = abs(velocity.dx)
            touchWall(at: CGPoint(x: Board.wallLeft, y: puck.y))
        } else if puck.x + r > Board.wallRight {
            puck.x = Board.wallRight - r
            velocity.dx = -abs(velocity.dx)
            touchWall(at: CGPoint(x: Board.wallRight, y: puck.y))
        }

        // 丸い角（ゴールの幅にはかからない）：角の内側へ戻し、壁の向きに対して鏡のように跳ね返す
        if let o = Board.cornerOverflow(of: puck, radius: r) {
            puck = o.point
            let outward = velocity.dx * o.normal.dx + velocity.dy * o.normal.dy
            if outward > 0 {
                velocity.dx -= 2 * outward * o.normal.dx
                velocity.dy -= 2 * outward * o.normal.dy
            }
            // normal は壁の外向き：パックの中心から半径ぶん外が壁に触れている点
            touchWall(at: CGPoint(x: puck.x + o.normal.dx * r, y: puck.y + o.normal.dy * r))
            return false
        }

        if puck.y - r < Board.wallTop {
            return checkGoal(top: true)
        } else if puck.y + r > Board.wallBottom {
            return checkGoal(top: false)
        }
        return false
    }

    /// 上下の壁に当たったときのゴール判定（壁を 4 分割した真ん中 2 区画がゴール）
    private func checkGoal(top: Bool) -> Bool {
        if puck.x > Board.goalLeft && puck.x < Board.goalRight {
            if top {
                score2 += 1   // 上のゴールに入った → プレイヤー2の得点
            } else {
                score1 += 1   // 下のゴールに入った → プレイヤー1の得点
            }
            isPuckMoving = false
            nextServeTowardBottom = !top   // 次は失点した側へ送り出す
            if rules.isDecided(score1: score1, score2: score2, inSuddenDeath: isSuddenDeath) {
                isOver = true
            }
            record()   // ゴールに入る瞬間もスロー再生に含める
            onGoal?(score1, score2, top)
            return true
        }

        // ゴール範囲外なら反射
        let r = Self.puckRadius
        if top {
            puck.y = Board.wallTop + r
            velocity.dy = abs(velocity.dy)
        } else {
            puck.y = Board.wallBottom - r
            velocity.dy = -abs(velocity.dy)
        }
        touchWall(at: CGPoint(x: puck.x, y: top ? Board.wallTop : Board.wallBottom))
        return false
    }

    private func touchWall(at point: CGPoint) {
        wallTouchedInStep = true
        wallHitPoint = point
    }

    /// 押し出したあとのパックとマレットが触れている点（マレットの縁の上）
    private func contactPoint(with m: Mallet) -> CGPoint {
        let k = m.radius / (m.radius + Self.puckRadius)
        return CGPoint(x: m.position.x + (puck.x - m.position.x) * k,
                       y: m.position.y + (puck.y - m.position.y) * k)
    }

    /// マレットとパックの当たり判定。小さいマレットほど速く打ち返す
    private func collide(with m: Mallet, fallbackAngle: CGFloat) -> Bool {
        let dx = puck.x - m.position.x
        let dy = puck.y - m.position.y
        let dist = hypot(dx, dy)
        let minDist = m.radius + Self.puckRadius
        guard dist < minDist else { return false }

        let angle = dist > 0 ? atan2(dy, dx) : fallbackAngle
        let speedFactor = Self.maxMalletRadius / m.radius
        let speed = clamp(Self.normalPuckSpeed * speedFactor, Self.minPuckSpeed, Self.maxPuckSpeed)

        velocity = CGVector(dx: speed * cos(angle), dy: speed * sin(angle))
        // めり込んだままにならないようマレットの外側へ押し出す
        puck = CGPoint(x: m.position.x + cos(angle) * minDist,
                       y: m.position.y + sin(angle) * minDist)
        return true
    }

    private func resetPuck(towardBottom: Bool) {
        puck = Board.center
        velocity = CGVector(dx: 0, dy: towardBottom ? Self.resetPuckSpeed : -Self.resetPuckSpeed)
        isPuckMoving = true
        lastHitTop = nil
        wallWasTouching = false
        wallSoundCooldown = 0
        recentFrames.removeAll()   // 中央へ瞬間移動した軌跡を描かないように
    }

    // MARK: - チュートリアル

    /// 指を受け付けない（チュートリアルでお手本を見せている間）。止めたときは置いている指も離したことにする
    private(set) var isTouchLocked = false

    func setTouchLocked(_ locked: Bool) {
        isTouchLocked = locked
        if locked {
            player1 = Control()
            player2 = Control()
        }
    }

    /// 上（赤）のマレットをなくす（盤の外に置いて、動かさず当たらない）
    func removeOpponent() {
        hasOpponent = false
        red.position = Self.offBoard
        player1 = Control()
    }

    /// パックを置いて動かす。velocity がゼロなら、マレットで打たれるまでその場で止まっている
    func placePuck(at point: CGPoint, velocity v: CGVector) {
        puck = point
        velocity = v
        isPuckMoving = true
        vanishesAtWall = false
        lastHitTop = nil
        wallWasTouching = false
        wallSoundCooldown = 0
        recentFrames.removeAll()   // 前の場所から瞬間移動した軌跡を描かないように
    }

    /// パックを盤の外へ片づける（止める）
    func removePuck() {
        isPuckMoving = false
        velocity = .zero
        vanishesAtWall = false
        puck = Self.offBoard
        recentFrames.removeAll()
    }

    /// 得点を 0 に戻す（チュートリアルでは何度ゴールしても試合が終わらないように）
    func clearScores() {
        score1 = 0
        score2 = 0
        isOver = false
    }

    /// 下（青）の人がいま置いている指の本数（0〜2）
    var bottomFingerCount: Int {
        (player2.first == nil ? 0 : 1) + (player2.second == nil ? 0 : 1)
    }

    /// パックが動いているか（止めて置いてあるだけのときも true）
    var isPuckInPlay: Bool { isPuckMoving }

    // MARK: - Utility

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(b.x - a.x, b.y - a.y)
    }

    private func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        max(lo, min(v, hi))
    }
}
