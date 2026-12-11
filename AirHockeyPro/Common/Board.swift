import SwiftUI

/// 盤面の座標系。
///
/// 背景画像（800 x 1280）と同じ大きさの「盤面座標」で全てを計算し、
/// 表示時に画面サイズへ拡大縮小する。Android 版は 1600 x 2560px の端末向けに
/// ピクセル値を直書きしていたので、その値を 1/2 にしたものが盤面座標になる。
enum Board {
    static let size = CGSize(width: 800, height: 1280)

    // 壁の座標（Android: left 280 / top 565 / right W-283 / bottom H-565）
    static let wallLeft: CGFloat = 140
    static let wallTop: CGFloat = 282.5
    static let wallRight: CGFloat = 658.5
    static let wallBottom: CGFloat = 997.5

    /// ハーフライン
    static let midY: CGFloat = 640
    /// ハーフラインからの無効エリアの高さ（Android: 100px）
    static let inactiveZone: CGFloat = 50

    static let center = CGPoint(x: 400, y: 640)
}

/// 盤面座標と画面座標の変換。盤面は縦横比を保ったまま画面中央に収める。
struct BoardSpace {
    let container: CGSize
    let rect: CGRect

    init(container: CGSize) {
        self.container = container
        guard container.width > 0, container.height > 0 else {
            rect = .zero
            return
        }
        let scale = min(container.width / Board.size.width, container.height / Board.size.height)
        let width = Board.size.width * scale
        let height = Board.size.height * scale
        rect = CGRect(x: (container.width - width) / 2,
                      y: (container.height - height) / 2,
                      width: width,
                      height: height)
    }

    var scale: CGFloat { rect.width / Board.size.width }

    /// 盤面座標 → 画面座標
    func point(_ p: CGPoint) -> CGPoint {
        CGPoint(x: rect.minX + p.x * scale, y: rect.minY + p.y * scale)
    }

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        point(CGPoint(x: x, y: y))
    }

    /// 盤面上の長さ → 画面上の長さ
    func length(_ value: CGFloat) -> CGFloat {
        value * scale
    }

    /// 画面座標 → 盤面座標
    func boardPoint(_ p: CGPoint) -> CGPoint {
        guard scale > 0 else { return .zero }
        return CGPoint(x: (p.x - rect.minX) / scale, y: (p.y - rect.minY) / scale)
    }

    var containerCenter: CGPoint {
        CGPoint(x: container.width / 2, y: container.height / 2)
    }
}

/// 背景画像を敷き、その上に盤面座標で配置した部品を重ねる画面の土台。
/// iPad は画像より横長なので、左右の余白には同じ画像を引き伸ばしたものを敷く。
struct BoardScreen<Content: View>: View {
    let imageName: String
    @ViewBuilder let content: (BoardSpace) -> Content

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size)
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
