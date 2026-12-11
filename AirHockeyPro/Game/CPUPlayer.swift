import CoreGraphics
import Foundation

/// CPU の強さ
enum CPUDifficulty: String, CaseIterable, Identifiable {
    case easy, normal, hard

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .easy: return "かんたん"
        case .normal: return "ふつう"
        case .hard: return "むずかしい"
        }
    }

    /// マレットが 1 フレームに動ける距離（盤面座標）
    var maxMalletSpeed: CGFloat {
        switch self {
        case .easy: return 5 * Board.unit
        case .normal: return 8 * Board.unit
        case .hard: return 12 * Board.unit
        }
    }

    /// パックの位置に気づくまでの遅れ（フレーム数。60 で 1 秒）
    var reactionFrames: Int {
        switch self {
        case .easy: return 14
        case .normal: return 7
        case .hard: return 2
        }
    }

    /// シュートの狙いのぶれ（ゴール中心からの最大のずれ・盤面座標）
    var aimError: CGFloat {
        switch self {
        case .easy: return 200
        case .normal: return 110
        case .hard: return 45
        }
    }

    /// マレットの大きさをどれだけ使い分けるか（0 = 変えない、1 = 場面ごとの理想の大きさまで変える）
    var sizeSkill: CGFloat {
        switch self {
        case .easy: return 0.3
        case .normal: return 0.5
        case .hard: return 0.8
        }
    }

    /// 向かってくるパックの行き先を予測して迎え撃つか（false だとパックの左右の位置を追うだけ）
    var predictsShots: Bool { self != .easy }

    /// 行き先の予測のずれ（最大・盤面座標）。0 だと完璧に読むので点が入らなくなる
    var predictionError: CGFloat {
        switch self {
        case .easy: return 0
        case .normal: return 55
        case .hard: return 36
        }
    }
}

/// CPU の思考。上側（赤・プレイヤー1）のマレットを動かす。
///
/// 人の指と同じく「どこにマレットを置き、どの大きさにするか」を毎フレーム決める。
/// このゲームでは打ち返す強さはマレットの大きさで決まり（小さいほど速い）、
/// 動かす速さには関係しないので、位置取りと大きさの使い分けで攻守をする。
/// 強さは移動の速さ・反応の遅れ・狙いのぶれ・大きさの使い分けの度合いで変える。
struct CPUPlayer {
    let difficulty: CPUDifficulty

    // 場面ごとの理想の大きさ（盤面座標の半径）
    /// 迎え撃つとき・ゴール前で構えるとき：大きめで止めやすく
    static let guardRadius: CGFloat = 40 * Board.unit
    /// 自陣のパックを打ちにいくとき：最小にして速いシュート
    static let shootRadius: CGFloat = GameEngine.minMalletRadius
    /// 横に速く往復するパックを止めるとき：最大
    static let catchRadius: CGFloat = GameEngine.maxMalletRadius
    /// 1 フレームに変えられる大きさ（人のピンチと同じく少しずつ）
    static let resizeSpeed: CGFloat = 0.5 * Board.unit

    /// 過去のパック位置（古い順）。reactionFrames ぶん遅れた位置を「見えている位置」とする
    private var history: [CGPoint] = []
    private var aimOffset: CGFloat = 0
    private var predictionOffset: CGFloat = 0
    private var wasPuckComing = false

    init(difficulty: CPUDifficulty) {
        self.difficulty = difficulty
    }

    /// 次のフレームのマレット（位置と大きさ）を返す
    mutating func nextMove(mallet: GameEngine.Mallet, puck actualPuck: CGPoint) -> GameEngine.Mallet {
        history.append(actualPuck)
        let keep = difficulty.reactionFrames + 2
        if history.count > keep {
            history.removeFirst(history.count - keep)
        }

        let puck = history[0]
        var velocity = history.count >= 2
            ? CGVector(dx: history[1].x - history[0].x, dy: history[1].y - history[0].y)
            : .zero
        // ゴール後にパックが中央へ戻った瞬間などの瞬間移動は速度とみなさない
        if hypot(velocity.dx, velocity.dy) > GameEngine.maxPuckSpeed * 1.5 {
            velocity = .zero
        }

        let r = mallet.radius
        let pr = GameEngine.puckRadius

        // パックが自陣に入るか、こちらへ向かってくるたびに、狙いと読みのずれを決め直す
        let inOwnHalf = puck.y < Board.midY
        let isComing = inOwnHalf || velocity.dy < -1.5 * Board.unit
        if isComing && !wasPuckComing {
            aimOffset = CGFloat.random(in: -difficulty.aimError...difficulty.aimError)
            predictionOffset = CGFloat.random(in: -difficulty.predictionError...difficulty.predictionError)
        }
        wasPuckComing = isComing

        let interceptY = Board.wallTop + r + 70
        let speed = hypot(velocity.dx, velocity.dy)
        let target: CGPoint
        let idealRadius: CGFloat

        if difficulty.predictsShots && velocity.dy < -1.5 * Board.unit && puck.y > interceptY {
            // 向かってくる：通り道で待ち構え、当たる角度で相手ゴールへ打ち返す
            target = interceptTarget(puck: puck, velocity: velocity, r: r, pr: pr, y: interceptY)
            idealRadius = Self.guardRadius
        } else if inOwnHalf && velocity.dy < 3 * Board.unit {
            if abs(velocity.dx) > 2 * abs(velocity.dy) && speed > 4 * Board.unit {
                // 横に速く往復している：通り道に立ち、少し奥側から当てて相手陣へ落とす
                target = CGPoint(x: mallet.position.x, y: puck.y - (r + pr) * 0.6)
                idealRadius = Self.catchRadius
            } else {
                // 自陣でゆっくり動いている：回り込んで打つ
                target = attackTarget(mallet: mallet.position, puck: puck, r: r, pr: pr)
                idealRadius = Self.shootRadius
            }
        } else {
            target = defendTarget(puck: puck, velocity: velocity, r: r)
            // 相手が打ってきそうなら構える大きさ、離れていくなら普段の大きさ
            idealRadius = velocity.dy < 0 ? Self.guardRadius : GameEngine.initialMalletRadius
        }

        // 大きさ：普段の大きさから理想の大きさへ、強さに応じた割合だけ近づける
        let base = GameEngine.initialMalletRadius
        let wanted = base + (idealRadius - base) * difficulty.sizeSkill
        let newRadius = r + min(max(wanted - r, -Self.resizeSpeed), Self.resizeSpeed)

        let minX = Board.wallLeft + newRadius, maxX = Board.wallRight - newRadius
        let minY = Board.wallTop + newRadius, maxY = Board.midY - Board.inactiveZone - newRadius

        // 1 フレームに動ける距離までしか動かない
        var dx = target.x - mallet.position.x
        var dy = target.y - mallet.position.y
        let dist = hypot(dx, dy)
        let maxStep = difficulty.maxMalletSpeed
        if dist > maxStep {
            dx *= maxStep / dist
            dy *= maxStep / dist
        }
        let position = CGPoint(x: min(max(mallet.position.x + dx, minX), maxX),
                               y: min(max(mallet.position.y + dy, minY), maxY))
        return GameEngine.Mallet(position: position, radius: newRadius)
    }

    /// 攻め：パックの奥（自分のゴール側）に回り込み、相手ゴールへ向けて打ち抜く
    private func attackTarget(mallet m: CGPoint, puck p: CGPoint, r: CGFloat, pr: CGFloat) -> CGPoint {
        let contact = r + pr

        // パックが自分より奥（自陣ゴール側）にあるときは、横から回り込んで戻る
        if p.y < m.y - pr * 0.5 {
            var side: CGFloat = m.x >= p.x ? 1 : -1
            let sideX = p.x + side * (contact + 8)
            if sideX < Board.wallLeft + r || sideX > Board.wallRight - r {
                side = -side
            }
            return CGPoint(x: p.x + side * (contact + 8), y: p.y - contact)
        }

        // 相手ゴールの狙った位置へ向かう方向
        let goal = CGPoint(x: Board.center.x + aimOffset, y: Board.wallBottom + 40)
        var d = CGVector(dx: goal.x - p.x, dy: goal.y - p.y)
        let len = max(hypot(d.dx, d.dy), 0.001)
        d.dx /= len
        d.dy /= len

        // マレットがパックの真後ろ（打ち出す方向の反対側）にいるか
        let ux = m.x - p.x, uy = m.y - p.y
        let behind = -(ux * d.dx + uy * d.dy)
        let lateral = abs(ux * d.dy - uy * d.dx)

        if behind > 0 && lateral < contact * 0.45 {
            // 打つ：パックを突き抜ける位置へ
            return CGPoint(x: p.x + d.dx * contact, y: p.y + d.dy * contact)
        }
        // 構える：パックの真後ろへ
        return CGPoint(x: p.x - d.dx * (contact + 10), y: p.y - d.dy * (contact + 10))
    }

    /// 迎え撃ち：パックが y の高さに来る位置を予測し、相手ゴールへ向かう角度で当たる位置に立つ
    private func interceptTarget(puck p: CGPoint, velocity v: CGVector, r: CGFloat, pr: CGFloat,
                                 y: CGFloat) -> CGPoint {
        let x = reflectedX(p.x + v.dx * (y - p.y) / v.dy) + predictionOffset
        let goal = CGPoint(x: Board.center.x + aimOffset, y: Board.wallBottom + 40)
        var d = CGVector(dx: goal.x - x, dy: goal.y - y)
        let len = max(hypot(d.dx, d.dy), 0.001)
        d.dx /= len
        d.dy /= len
        // 当たった瞬間の「マレット→パック」の向きがそのままパックの飛ぶ向きになる
        let contact = (r + pr) * 0.9
        return CGPoint(x: x - d.dx * contact, y: y - d.dy * contact)
    }

    /// 守り：自陣ゴールの前で、パックが来そうな位置に構える
    private func defendTarget(puck p: CGPoint, velocity v: CGVector, r: CGFloat) -> CGPoint {
        let homeY = Board.wallTop + r + 40
        var x: CGFloat

        if difficulty.predictsShots && v.dy < -0.5 {
            // パックが向かってくる：ゴール前の高さに来たときの x を壁の反射込みで予測
            let frames = (homeY - p.y) / v.dy
            x = reflectedX(p.x + v.dx * frames)
        } else {
            // パックの左右の位置に軽くついていく
            x = Board.center.x + (p.x - Board.center.x) * 0.45
        }

        x = min(max(x, Board.goalLeft - 10), Board.goalRight + 10)
        return CGPoint(x: x, y: homeY)
    }

    /// 左右の壁で跳ね返ることを考慮した x 座標
    private func reflectedX(_ x: CGFloat) -> CGFloat {
        let lo = Board.wallLeft + GameEngine.puckRadius
        let hi = Board.wallRight - GameEngine.puckRadius
        let width = hi - lo
        var t = (x - lo).truncatingRemainder(dividingBy: 2 * width)
        if t < 0 { t += 2 * width }
        if t > width { t = 2 * width - t }
        return lo + t
    }
}
