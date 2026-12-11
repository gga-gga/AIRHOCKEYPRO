import SwiftUI

/// 対戦画面の座標系（デザインカンプ 900 x 1300 と同じ寸法の「盤面座標」）。
///
/// 盤面・マレット・パックはすべてこの座標で計算・描画し、表示時に
/// 画面サイズへ拡大縮小する（BoardSpace）。画像は使わずコードで描くので、
/// どの iPad でも縦横比を保ったままくっきり表示される。
enum Board {
    static let size = CGSize(width: 900, height: 1300)

    // 白いプレイ面（描画用）。外側に細い灰色のクッション、その外側に黒い枠がある
    static let playLeft: CGFloat = 160
    static let playTop: CGFloat = 270
    static let playRight: CGFloat = 739
    static let playBottom: CGFloat = 1035

    // パックが跳ね返る壁＝黒い枠の内側の縁（角は丸い）
    static let wallLeft: CGFloat = 153
    static let wallTop: CGFloat = 263
    static let wallRight: CGFloat = 746
    static let wallBottom: CGFloat = 1042
    static let wallCornerRadius: CGFloat = 50

    /// 盤面の中心（センターライン上）
    static let center = CGPoint(x: (wallLeft + wallRight) / 2, y: (wallTop + wallBottom) / 2)
    static var midY: CGFloat { center.y }

    /// Android 版のフィールド幅（盤面座標で 518.5）を 1 とした倍率。
    /// 速さ・大きさなど Android 版で調整した値はこれを掛けて使う。
    static let unit: CGFloat = (playRight - playLeft) / 518.5

    /// ハーフラインからの無効エリアの高さ（Android: 100px）
    static let inactiveZone: CGFloat = 50 * unit

    /// ゴールの幅：白いプレイ面の幅を 4 分割した真ん中 2 区画
    static var goalLeft: CGFloat { playLeft + (playRight - playLeft) / 4 }
    static var goalRight: CGFloat { playRight - (playRight - playLeft) / 4 }

    /// 半径 radius の円（パック・マレット）が壁の丸い角からはみ出していれば、
    /// 角の内側へ押し戻した中心と、壁から外へ向かう向き（単位ベクトル）を返す
    static func cornerOverflow(of p: CGPoint, radius: CGFloat) -> (point: CGPoint, normal: CGVector)? {
        let cornerR = wallCornerRadius
        // 角の丸みより大きい円は、四角い壁の判定だけで角に収まる
        guard radius < cornerR else { return nil }

        let cx: CGFloat
        if p.x < wallLeft + cornerR { cx = wallLeft + cornerR }
        else if p.x > wallRight - cornerR { cx = wallRight - cornerR }
        else { return nil }

        let cy: CGFloat
        if p.y < wallTop + cornerR { cy = wallTop + cornerR }
        else if p.y > wallBottom - cornerR { cy = wallBottom - cornerR }
        else { return nil }

        let dx = p.x - cx, dy = p.y - cy
        let d = hypot(dx, dy)
        let limit = cornerR - radius
        guard d > limit, d > 0 else { return nil }
        let n = CGVector(dx: dx / d, dy: dy / d)
        return (CGPoint(x: cx + n.dx * limit, y: cy + n.dy * limit), n)
    }
}

/// タイトル・結果・履歴画面の背景画像（800 x 1280）の座標系
enum ImageArt {
    static let size = CGSize(width: 800, height: 1280)
}

/// デザイン座標と画面座標の変換。デザインは縦横比を保ったまま画面中央に収める。
struct BoardSpace {
    let container: CGSize
    let design: CGSize
    let rect: CGRect

    init(container: CGSize, design: CGSize) {
        self.container = container
        self.design = design
        guard container.width > 0, container.height > 0 else {
            rect = .zero
            return
        }
        let scale = min(container.width / design.width, container.height / design.height)
        let width = design.width * scale
        let height = design.height * scale
        rect = CGRect(x: (container.width - width) / 2,
                      y: (container.height - height) / 2,
                      width: width,
                      height: height)
    }

    var scale: CGFloat { rect.width / design.width }

    /// デザイン座標 → 画面座標の変換行列
    var transform: CGAffineTransform {
        CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: rect.minX, ty: rect.minY)
    }

    /// デザイン座標 → 画面座標
    func point(_ p: CGPoint) -> CGPoint {
        CGPoint(x: rect.minX + p.x * scale, y: rect.minY + p.y * scale)
    }

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        point(CGPoint(x: x, y: y))
    }

    /// デザイン上の長さ → 画面上の長さ
    func length(_ value: CGFloat) -> CGFloat {
        value * scale
    }

    /// 画面座標 → デザイン座標
    func boardPoint(_ p: CGPoint) -> CGPoint {
        guard scale > 0 else { return .zero }
        return CGPoint(x: (p.x - rect.minX) / scale, y: (p.y - rect.minY) / scale)
    }

    var containerCenter: CGPoint {
        CGPoint(x: container.width / 2, y: container.height / 2)
    }
}

/// 背景画像を敷き、その上にデザイン座標で配置した部品を重ねる画面の土台。
/// （タイトル・結果・履歴画面用）iPad は画像より横長なので、
/// 左右の余白には同じ画像を引き伸ばしたものを敷く。
struct BoardScreen<Content: View>: View {
    let imageName: String
    @ViewBuilder let content: (BoardSpace) -> Content

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: ImageArt.size)
            ZStack(alignment: .topLeading) {
                Image(imageName)
                    .resizable()
                    .frame(width: geo.size.width, height: geo.size.height)

                Image(imageName)
                    .resizable()
                    .frame(width: space.rect.width, height: space.rect.height)
                    .offset(x: space.rect.minX, y: space.rect.minY)

                content(space)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .ignoresSafeArea(.keyboard)
    }
}
