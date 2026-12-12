import UIKit

/// マレットとパックの絵。対戦画面では毎フレーム描かず、ここで 1 回だけ画像にしておき、
/// レイヤーに貼って大きさに合わせて伸縮する（ピンチで大きさが変わっても描き直さない）。
///
/// 線の太さ・影・つやはすべて半径に対する割合で描くので、どの大きさでも同じ形に見える。
/// 画像は影のぶんだけ余白を付けてあり、1 辺は半径の 2 × canvasScale 倍。
enum PieceArt {
    /// 画像の 1 辺 ÷ 駒の直径（影が切れないための余白込み）
    static let canvasScale: CGFloat = 1.5

    enum Team {
        case red, blue

        fileprivate var colors: (base: UIColor, light: UIColor, deep: UIColor) {
            switch self {
            case .red: return (UIColor(hex: 0xC00000), UIColor(hex: 0xFF4A4A), UIColor(hex: 0x6E0000))
            case .blue: return (UIColor(hex: 0x156082), UIColor(hex: 0x38C8FF), UIColor(hex: 0x0A3446))
            }
        }
    }

    /// マレット：土台と持ち手の 2 段。持ち手が土台に影を落とし、頂点につや。
    /// pixelRadius は画像のピクセル数で数えた半径（大きく描いておけば縮めてもきれい）
    static func mallet(_ team: Team, pixelRadius r: CGFloat) -> CGImage? {
        let colors = team.colors
        return draw(pixelRadius: r) { g, c in
            // 台に落ちる影
            g.saveGState()
            g.setShadow(offset: CGSize(width: r * 0.08, height: r * 0.14), blur: r * 0.35,
                        color: UIColor.black.withAlphaComponent(0.45).cgColor)
            fillCircle(g, c, r, .black)
            g.restoreGState()

            // 土台：外へ行くほど深い色（ふちが落ちて見える）
            radial(g, clip: (c, r * 0.95),
                   from: (offset(c, -0.3 * r, -0.35 * r), r * 0.1), to: (c, r * 1.05),
                   stops: [(0, colors.light), (0.55, colors.base), (1, colors.deep)])
            // ふちの光と、土台の溝
            arc(g, c, r * 0.86, from: 1.05, to: 1.6, width: r * 0.05, UIColor.white.withAlphaComponent(0.35))
            strokeCircle(g, c, r * 0.74, width: r * 0.035, UIColor.black.withAlphaComponent(0.35))

            // 持ち手（土台に影を落とす）
            g.saveGState()
            g.setShadow(offset: CGSize(width: r * 0.05, height: r * 0.09), blur: r * 0.16,
                        color: UIColor.black.withAlphaComponent(0.5).cgColor)
            fillCircle(g, c, r * 0.46, colors.base)
            g.restoreGState()
            radial(g, clip: (c, r * 0.46),
                   from: (offset(c, -0.16 * r, -0.2 * r), r * 0.02), to: (c, r * 0.5),
                   stops: [(0, .white), (0.18, colors.light), (1, colors.base)])
            strokeCircle(g, c, r * 0.46, width: r * 0.025, UIColor.black.withAlphaComponent(0.4))

            // 持ち手の頂点のつや（斜めに寝かせただ円）
            g.saveGState()
            g.translateBy(x: c.x - 0.15 * r, y: c.y - 0.19 * r)
            g.rotate(by: -0.6)
            g.scaleBy(x: 1, y: 0.6)
            radial(g, clip: (.zero, r * 0.2), from: (.zero, 0), to: (.zero, r * 0.2),
                   stops: [(0, UIColor.white.withAlphaComponent(0.75)), (1, UIColor.white.withAlphaComponent(0))])
            g.restoreGState()

            // 外側の黒い縁
            strokeCircle(g, c, r * 0.975, width: r * 0.05, .black)
        }
    }

    /// パック：明るめの側面のふちと、少しへこんだ天面
    static func puck(pixelRadius r: CGFloat) -> CGImage? {
        draw(pixelRadius: r) { g, c in
            g.saveGState()
            g.setShadow(offset: CGSize(width: r * 0.1, height: r * 0.16), blur: r * 0.4,
                        color: UIColor.black.withAlphaComponent(0.5).cgColor)
            fillCircle(g, c, r, .black)
            g.restoreGState()

            radial(g, clip: (c, r * 0.96),
                   from: (offset(c, -0.35 * r, -0.4 * r), r * 0.1), to: (c, r),
                   stops: [(0, UIColor(hex: 0x7A7A7A)), (1, UIColor(hex: 0x3A3A3A))])
            radial(g, clip: (c, r * 0.78),
                   from: (offset(c, 0.2 * r, 0.25 * r), r * 0.05), to: (c, r * 0.8),
                   stops: [(0, UIColor(hex: 0x3C3C3C)), (1, UIColor(hex: 0x1B1B1B))])
            strokeCircle(g, c, r * 0.52, width: r * 0.06, UIColor.white.withAlphaComponent(0.09))
            arc(g, c, r * 0.87, from: 1.08, to: 1.5, width: r * 0.08, UIColor.white.withAlphaComponent(0.45))
            strokeCircle(g, c, r * 0.975, width: r * 0.06, .black)
        }
    }

    // MARK: - 描画の下ごしらえ

    /// 影のぼかし・ずれは拡大率の影響を受けないので、倍率 1（1 ポイント = 1 ピクセル）で描く
    private static func draw(pixelRadius r: CGFloat, _ body: (CGContext, CGPoint) -> Void) -> CGImage? {
        guard r >= 1 else { return nil }
        let side = (r * 2 * canvasScale).rounded(.up)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            body(ctx.cgContext, CGPoint(x: side / 2, y: side / 2))
        }
        return image.cgImage
    }

    private static func offset(_ p: CGPoint, _ dx: CGFloat, _ dy: CGFloat) -> CGPoint {
        CGPoint(x: p.x + dx, y: p.y + dy)
    }

    private static func circle(_ c: CGPoint, _ r: CGFloat) -> CGRect {
        CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
    }

    private static func fillCircle(_ g: CGContext, _ c: CGPoint, _ r: CGFloat, _ color: UIColor) {
        g.setFillColor(color.cgColor)
        g.fillEllipse(in: circle(c, r))
    }

    private static func strokeCircle(_ g: CGContext, _ c: CGPoint, _ r: CGFloat, width: CGFloat, _ color: UIColor) {
        g.setStrokeColor(color.cgColor)
        g.setLineWidth(width)
        g.strokeEllipse(in: circle(c, r))
    }

    /// 円弧（角度は π の倍数。0 が右、時計回り）
    private static func arc(_ g: CGContext, _ c: CGPoint, _ r: CGFloat, from a: CGFloat, to b: CGFloat,
                            width: CGFloat, _ color: UIColor) {
        g.saveGState()
        g.setStrokeColor(color.cgColor)
        g.setLineWidth(width)
        g.setLineCap(.round)
        g.addArc(center: c, radius: r, startAngle: a * .pi, endAngle: b * .pi, clockwise: false)
        g.strokePath()
        g.restoreGState()
    }

    /// 円で切り抜いて、2 つの円の間の放射グラデーションで塗る
    private static func radial(_ g: CGContext, clip: (center: CGPoint, radius: CGFloat),
                               from: (center: CGPoint, radius: CGFloat), to: (center: CGPoint, radius: CGFloat),
                               stops: [(CGFloat, UIColor)]) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: stops.map { $0.1.cgColor } as CFArray,
                                        locations: stops.map { $0.0 }) else { return }
        g.saveGState()
        g.addEllipse(in: circle(clip.center, clip.radius))
        g.clip()
        g.drawRadialGradient(gradient, startCenter: from.center, startRadius: from.radius,
                             endCenter: to.center, endRadius: to.radius,
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        g.restoreGState()
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
