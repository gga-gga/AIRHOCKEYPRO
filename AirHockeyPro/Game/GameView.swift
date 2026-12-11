import SwiftUI
import UIKit

/// マレット・パックの描画とマルチタッチ入力（Android 版 GameView の描画・タッチ部分）。
/// 背景・台は SwiftUI 側（GameTableView）が描くので、このビューは透明。
final class GameView: UIView {
    private let controller: GameController

    private let redLayer = CALayer()
    private let blueLayer = CALayer()
    private let puckLayer = CALayer()
    /// パックの軌跡（新しい順）。速いときだけ見える
    private let trailLayers: [CALayer] = (0..<8).map { _ in CALayer() }

    // 軌跡の色：最後に打った側の明るい色。まだ誰も打っていなければ灰色
    private static let redTrail = UIColor(red: 1, green: 0, blue: 0, alpha: 1).cgColor
    private static let blueTrail = UIColor(red: 0, green: 0xB0 / 255, blue: 0xF0 / 255, alpha: 1).cgColor
    private static let neutralTrail = UIColor(white: 0x59 / 255, alpha: 1).cgColor

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var accumulator: CFTimeInterval = 0
    private var space = BoardSpace(container: .zero, design: Board.size)

    init(controller: GameController) {
        self.controller = controller
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear

        // 配色はデザインに合わせる（赤 #C00000 / 青 #156082 / パックは枠と同じ濃い灰色）
        let red = UIColor(red: 0xC0 / 255, green: 0, blue: 0, alpha: 1)
        let blue = UIColor(red: 0x15 / 255, green: 0x60 / 255, blue: 0x82 / 255, alpha: 1)
        let puck = UIColor(white: 0x59 / 255, alpha: 1)
        for trail in trailLayers {
            trail.opacity = 0
            layer.addSublayer(trail)
        }
        for (piece, color) in [(redLayer, red), (blueLayer, blue), (puckLayer, puck)] {
            piece.backgroundColor = color.cgColor
            piece.borderColor = UIColor.black.cgColor
            layer.addSublayer(piece)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        space = BoardSpace(container: bounds.size, design: Board.size)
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

        accumulator += dt
        while accumulator >= GameEngine.timeStep {
            controller.step()
            accumulator -= GameEngine.timeStep
            if !controller.isRunning { break }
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
        puckLayer.opacity = puck.opacity
        place(puckLayer, at: current.puck, radius: GameEngine.puckRadius * puck.scale)
        renderTrail(history: frames.dropLast(), head: current)
        CATransaction.commit()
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
    private func renderTrail(history: ArraySlice<GameEngine.Snapshot>, head: GameEngine.Snapshot) {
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
            trail.opacity = Float(0.55 * strength * fade)

            let r = space.length(GameEngine.puckRadius * (0.95 - 0.5 * CGFloat(i) / CGFloat(trailLayers.count)))
            trail.backgroundColor = color
            trail.bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
            trail.position = space.point(p)
            trail.cornerRadius = r
        }
    }

    private func place(_ piece: CALayer, at center: CGPoint, radius: CGFloat) {
        let r = space.length(radius)
        piece.bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
        piece.position = space.point(center)
        piece.cornerRadius = r
        piece.borderWidth = space.length(2.5 * Board.unit) // Android: 5px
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
