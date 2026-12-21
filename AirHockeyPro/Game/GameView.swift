import SwiftUI
import UIKit

/// マレット・パックの描画とマルチタッチ入力（Android 版 GameView の描画・タッチ部分）。
/// 背景・台は SwiftUI 側（GameTableView）が描くので、このビューは透明。
final class GameView: UIView {
    private let controller: GameController

    private let redLayer = CALayer()
    private let blueLayer = CALayer()
    private let puckLayer = CALayer()
    /// ゴールラインの向こうへ進んだパックを、ラインで切って隠すためのマスク（見えるのはラインの手前だけ）
    private let puckMask: CALayer = {
        let mask = CALayer()
        mask.backgroundColor = UIColor.black.cgColor
        return mask
    }()
    /// パックの軌跡（新しい順）。速いときだけ見える
    private let trailLayers: [CALayer] = (0..<8).map { _ in CALayer() }

    // 軌跡の色：最後に打った側の明るい色。まだ誰も打っていなければ灰色
    private static let redTrail = UIColor(red: 1, green: 0, blue: 0, alpha: 1).cgColor
    private static let blueTrail = UIColor(red: 0, green: 0xB0 / 255, blue: 0xF0 / 255, alpha: 1).cgColor
    private static let neutralTrail = UIColor(white: 0x59 / 255, alpha: 1).cgColor

    /// 衝突の輪（壁・マレットに当たった場所から広がって消える）。足りなければ古い輪から使い回す
    private let ringLayers: [CALayer] = (0..<6).map { _ in CALayer() }
    private var rings: [(impact: GameController.Impact, start: CFTimeInterval)?] = Array(repeating: nil, count: 6)
    private var nextRing = 0
    /// いまのフレームの時刻（CADisplayLink の timestamp）
    private var now: CFTimeInterval = 0

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var accumulator: CFTimeInterval = 0
    private var space = BoardSpace(container: .zero, design: Board.size)
    /// いま貼ってあるマレットの絵の半径（ピクセル）。画面の大きさが変わったら描き直す
    private var artPixelRadius: CGFloat = 0

    init(controller: GameController) {
        self.controller = controller
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear

        for trail in trailLayers {
            trail.opacity = 0
            layer.addSublayer(trail)
        }
        // マレットとパックは PieceArt で描いた画像を貼り、大きさに合わせて伸縮する
        for piece in [redLayer, blueLayer, puckLayer] {
            piece.contentsGravity = .resize
            piece.minificationFilter = .trilinear
            piece.magnificationFilter = .linear
            layer.addSublayer(piece)
        }
        // 輪はマレットの上・パックの下（大きいマレットでも輪が隠れず、パックは輪に隠れない）
        for ring in ringLayers {
            ring.opacity = 0
            layer.insertSublayer(ring, below: puckLayer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        space = BoardSpace(container: bounds.size, design: Board.size)
        updateArt()
        render()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            startLoop()
        } else {
            stopLoop()
        }
    }

    // MARK: - ゲームループ

    private func startLoop() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: DisplayLinkProxy(owner: self),
                                 selector: #selector(DisplayLinkProxy.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopLoop() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = nil
        accumulator = 0
    }

    /// 画面のリフレッシュレート（60/120Hz）に関係なく、ロジックは 1/60 秒刻みで進める
    fileprivate func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        self.now = now
        defer { lastTimestamp = now }

        guard let last = lastTimestamp else { return }
        let dt = min(now - last, 0.1)

        if !controller.isPaused {
            controller.advanceCallout(by: dt)
        }

        // ゴール後の演出中は試合を止め、スロー再生を表示する
        if controller.isInGoalSequence {
            accumulator = 0
            if !controller.isPaused {
                controller.advanceGoalSequence(by: dt)
            }
            render()
            return
        }

        guard controller.isRunning else {
            accumulator = 0
            return
        }

        if controller.isInCountdown {
            controller.advanceCountdown(by: dt)
        }
        if controller.isResuming {
            controller.advanceResume(by: dt)
        }

        accumulator += dt
        while accumulator >= GameEngine.timeStep {
            controller.step()
            accumulator -= GameEngine.timeStep
            if !controller.isRunning { break }
        }
        for impact in controller.takeImpacts() {
            rings[nextRing] = (impact, now)
            nextRing = (nextRing + 1) % rings.count
        }
        render()
    }

    // MARK: - 描画

    private func render() {
        guard space.scale > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let frames = controller.displayedFrames
        let current = controller.isInGoalSequence ? (frames.last ?? controller.engine.snapshot)
                                                  : controller.engine.snapshot
        place(redLayer, at: current.red.position, radius: current.red.radius)
        place(blueLayer, at: current.blue.position, radius: current.blue.radius)
        let puck = puckAppearance()
        var puckPoint = current.puck
        var goalLine: (y: CGFloat, top: Bool)?
        var trailFade: Float = 1
        // ゴールに入ったら、そのままの勢いでゴールラインの向こうへ進み、ラインの先（ゴールの枠）の下に隠れていく
        if let sink = controller.goalSink(now: now) {
            let top = current.puck.y < Board.midY
            puckPoint = Self.pastGoalLine(current.puck, step: sink.step, top: top, seconds: sink.time)
            goalLine = (top ? Board.wallTop : Board.wallBottom, top)
            trailFade = Float(max(0, 1 - sink.time / 0.25))
        }
        puckLayer.opacity = puck.opacity
        place(puckLayer, at: puckPoint, radius: GameEngine.puckRadius * puck.scale)
        clipPuck(at: goalLine)
        renderTrail(history: frames.dropLast(), head: current, fade: trailFade)
        renderRings()
        CATransaction.commit()
    }

    /// ゴールに入ったパックの位置：ゴールの瞬間の動きのまま、ゴールラインの向こうへ進む。
    /// ゆっくりのパックでも止まって見えないよう、ラインを越える向きには最低限の速さで進ませ、隠れきったら止める
    private static func pastGoalLine(_ p: CGPoint, step: CGVector, top: Bool, seconds t: Double) -> CGPoint {
        let minStep = 6 * Board.unit
        let inward = abs(step.dy)
        let dy = max(inward, minStep) * (top ? -1 : 1)
        // 横の動きは、ラインを越える向きを速めたのと同じ割合で（ただし越える向きより大きくはしない）
        let dx = inward > 0.01 ? min(max(step.dx * abs(dy) / inward, -abs(dy)), abs(dy)) : 0
        let frames = CGFloat(t / GameEngine.timeStep)
        let travel = min(frames, GameEngine.puckRadius * 2.6 / abs(dy))   // 直径と影のぶん進めば隠れきる
        return CGPoint(x: p.x + dx * travel, y: p.y + dy * travel)
    }

    /// パックをゴールラインで切る。line が nil なら切らない
    private func clipPuck(at line: (y: CGFloat, top: Bool)?) {
        guard let line else {
            puckLayer.mask = nil
            return
        }
        let side = puckLayer.bounds.height
        // パックの絵の中での、ラインの高さ
        let lineInLayer = side / 2 + (space.point(CGPoint(x: 0, y: line.y)).y - puckLayer.position.y)
        let cut = min(max(lineInLayer, 0), side)
        puckMask.frame = line.top
            ? CGRect(x: 0, y: cut, width: puckLayer.bounds.width, height: side - cut)
            : CGRect(x: 0, y: 0, width: puckLayer.bounds.width, height: cut)
        puckLayer.mask = puckMask
    }

    /// カウントダウン中はパックを隠し、GO! で上から落ちてくるように大きめから縮めて出す
    private func puckAppearance() -> (opacity: Float, scale: CGFloat) {
        guard let t = controller.countdown.elapsed else { return (1, 1) }
        let progress = (t - GameController.goTime) / 0.18
        guard progress > 0 else { return (0, 1) }
        let k = min(progress, 1)
        let eased = 1 - pow(1 - k, 3)
        return (Float(k), 1.8 - 0.8 * CGFloat(eased))
    }

    /// パックの軌跡。1 フレームに進んだ距離が大きいほど濃く、古いほど薄く小さく
    private func renderTrail(history: ArraySlice<GameEngine.Snapshot>, head: GameEngine.Snapshot, fade puckFade: Float = 1) {
        let points = history.suffix(trailLayers.count).map(\.puck) + [head.puck]   // 古い順
        let color: CGColor
        switch head.lastHitTop {
        case true?: color = Self.redTrail
        case false?: color = Self.blueTrail
        case nil: color = Self.neutralTrail
        }

        for (i, trail) in trailLayers.enumerated() {
            let index = points.count - 2 - i
            guard index >= 0 else {
                trail.opacity = 0
                continue
            }
            let p = points[index]
            let next = points[index + 1]
            let speed = hypot(next.x - p.x, next.y - p.y)
            // 普段の速さ（10）くらいから見え始め、最高速（25）付近で最も濃い
            let strength = min(max((speed - 9 * Board.unit) / (16 * Board.unit), 0), 1)
            let fade = 1 - CGFloat(i + 1) / CGFloat(trailLayers.count + 1)
            trail.opacity = Float(0.55 * strength * fade) * puckFade

            let r = space.length(GameEngine.puckRadius * (0.95 - 0.5 * CGFloat(i) / CGFloat(trailLayers.count)))
            trail.backgroundColor = color
            trail.bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
            trail.position = space.point(p)
            trail.cornerRadius = r
        }
    }

    /// 衝突の輪。当たった場所から広がりながら細く薄くなる。中は当たった瞬間だけ淡く光る。
    /// マレットで打ったときは大きく濃く、壁で跳ね返ったときは小さく控えめに。速いほど大きく濃く
    private func renderRings() {
        for (i, ring) in ringLayers.enumerated() {
            guard let entry = rings[i] else {
                ring.opacity = 0
                continue
            }
            let impact = entry.impact
            let duration = impact.isMalletHit ? 0.3 : 0.22
            let k = CGFloat((now - entry.start) / duration)
            guard k >= 0, k < 1 else {
                rings[i] = nil
                ring.opacity = 0
                continue
            }
            let s = impact.strength
            let eased = 1 - pow(1 - k, 3)
            // 広がる大きさ（パックの半径の何倍まで）
            let reach = impact.isMalletHit ? 2.8 + 1.8 * s : 1.6 + 0.8 * s
            let r = space.length(GameEngine.puckRadius * (0.8 + (reach - 0.8) * eased))
            let alpha = impact.isMalletHit ? 0.55 + 0.35 * s : 0.35 + 0.3 * s

            let color: CGColor
            switch impact.top {
            case true?: color = Self.redTrail
            case false?: color = Self.blueTrail
            case nil: color = Self.neutralTrail
            }
            ring.bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
            ring.cornerRadius = r
            ring.position = space.point(impact.point)
            ring.borderColor = color
            ring.borderWidth = space.length(Board.unit * (0.6 + 2.6 * (1 - k)))
            ring.backgroundColor = color.copy(alpha: 0.35 * max(0, 1 - 3 * k))
            ring.opacity = Float(alpha * (1 - k))
        }
    }

    /// 駒を置く。画像には影のぶんの余白があるので、直径の canvasScale 倍の大きさで貼る
    private func place(_ piece: CALayer, at center: CGPoint, radius: CGFloat) {
        let side = space.length(radius) * 2 * PieceArt.canvasScale
        piece.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        piece.position = space.point(center)
    }

    /// マレットは最大の大きさ、パックは GO! で大きめに出るぶん 2 倍で描いておき、縮めて使う
    private func updateArt() {
        let scale = traitCollection.displayScale > 0 ? traitCollection.displayScale : 2
        let malletRadius = (space.length(GameEngine.maxMalletRadius) * scale).rounded(.up)
        guard malletRadius >= 1, abs(malletRadius - artPixelRadius) >= 1 else { return }
        artPixelRadius = malletRadius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        redLayer.contents = PieceArt.mallet(.red, pixelRadius: malletRadius)
        blueLayer.contents = PieceArt.mallet(.blue, pixelRadius: malletRadius)
        puckLayer.contents = PieceArt.puck(pixelRadius: (space.length(GameEngine.puckRadius) * scale * 2).rounded(.up))
        CATransaction.commit()
    }

    // MARK: - タッチ

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        controller.skipReplay()
        for touch in touches {
            controller.engine.touchBegan(id: ObjectIdentifier(touch),
                                         at: space.boardPoint(touch.location(in: self)))
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            controller.engine.touchMoved(id: ObjectIdentifier(touch),
                                         to: space.boardPoint(touch.location(in: self)))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            controller.engine.touchEnded(id: ObjectIdentifier(touch))
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}

/// CADisplayLink がビューを強参照し続けないための中継
private final class DisplayLinkProxy: NSObject {
    weak var owner: GameView?

    init(owner: GameView) {
        self.owner = owner
    }

    @objc func tick(_ link: CADisplayLink) {
        owner?.tick(link)
    }
}

struct GameViewRepresentable: UIViewRepresentable {
    let controller: GameController

    func makeUIView(context: Context) -> GameView {
        GameView(controller: controller)
    }

    func updateUIView(_ uiView: GameView, context: Context) {}
}
