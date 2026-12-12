import UIKit

/// マレットとパックの絵。対戦画面では毎フレーム描かず、ここで 1 回だけ画像にしておき、
/// レイヤーに貼って大きさに合わせて伸縮する（ピンチで大きさが変わっても描き直さない）。
///
/// 線の太さ・影はすべて半径に対する割合で描くので、どの大きさでも同じ形に見える。
/// 画像は影のぶんだけ余白を付けてあり、1 辺は半径の 2 × canvasScale 倍。
enum PieceArt {
    /// 画像の 1 辺 ÷ 駒の直径（影が切れないための余白込み）
    static let canvasScale: CGFloat = 1.5

    enum Team {
        case red, blue

        /// 外側の色と、持ち手の明るい色
        fileprivate var colors: (base: UIColor, light: UIColor) {
            switch self {
            case .red: return (UIColor(hex: 0xC00000), UIColor(hex: 0xFF5A5A))
            case .blue: return (UIColor(hex: 0x156082), UIColor(hex: 0x3FB8E8))
            }
        }
    }

    /// マレット：平らな 2 色の円（外側がチームの色、内側の持ち手が明るい色）に黒い縁。
    /// pixelRadius は画像のピクセル数で数えた半径（大きく描いておけば縮めてもきれい）
    static func mallet(_ team: Team, pixelRadius r: CGFloat) -> CGImage? {
        let colors = team.colors
        return draw(pixelRadius: r) { g, c in
            shadow(g, c, r)
            fillCircle(g, c, r * 0.95, colors.base)
            // 持ち手
            fillCircle(g, c, r * 0.5, colors.light)
            strokeCircle(g, c, r * 0.5, width: r * 0.04, UIColor.black.withAlphaComponent(0.3))
            strokeCircle(g, c, r * 0.975, width: r * 0.05, .black)
        }
    }

    /// パック：濃い灰色の円に、ひと回り小さい暗い円と黒い縁
    static func puck(pixelRadius r: CGFloat) -> CGImage? {
        draw(pixelRadius: r) { g, c in
            shadow(g, c, r)
            fillCircle(g, c, r * 0.95, UIColor(hex: 0x595959))
            fillCircle(g, c, r * 0.6, UIColor(hex: 0x404040))
            strokeCircle(g, c, r * 0.97, width: r * 0.07, .black)
        }
    }

    /// 台に落ちる薄い影（右下に少しずらす）
    private static func shadow(_ g: CGContext, _ c: CGPoint, _ r: CGFloat) {
        g.saveGState()
        g.setShadow(offset: CGSize(width: r * 0.06, height: r * 0.1), blur: r * 0.2,
                    color: UIColor.black.withAlphaComponent(0.3).cgColor)
        fillCircle(g, c, r, .black)
        g.restoreGState()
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
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
