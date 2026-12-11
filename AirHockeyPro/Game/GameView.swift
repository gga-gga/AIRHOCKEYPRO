import SwiftUI
import UIKit

/// マレット・パックの描画とマルチタッチ入力（Android 版 GameView の描画・タッチ部分）。
/// 背景画像は SwiftUI 側（BoardScreen）が描くので、このビューは透明。
final class GameView: UIView {
    private let controller: GameController

    private let redLayer = CALayer()
    private let blueLayer = CALayer()
    private let puckLayer = CALayer()

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var accumulator: CFTimeInterval = 0
    private var space = BoardSpace(container: .zero)

    init(controller: GameController) {
        self.controller = controller
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear

        for (piece, color) in [(redLayer, UIColor.red), (blueLayer, UIColor.blue), (puckLayer, UIColor.white)] {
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
        space = BoardSpace(container: bounds.size)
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

        guard controller.isRunning, let last = lastTimestamp else {
            accumulator = 0
            return
        }

        accumulator += min(now - last, 0.1)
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
        let engine = controller.engine
        place(redLayer, at: engine.red.position, radius: engine.red.radius)
        place(blueLayer, at: engine.blue.position, radius: engine.blue.radius)
        place(puckLayer, at: engine.puck, radius: GameEngine.puckRadius)
        CATransaction.commit()
    }

    private func place(_ piece: CALayer, at center: CGPoint, radius: CGFloat) {
        let r = space.length(radius)
        piece.bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
        piece.position = space.point(center)
        piece.cornerRadius = r
        piece.borderWidth = space.length(2.5) // Android: 5px
    }

    // MARK: - タッチ

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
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
