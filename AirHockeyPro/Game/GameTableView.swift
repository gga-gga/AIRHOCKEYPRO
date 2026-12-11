import SwiftUI

/// 対戦画面の配色（デザインカンプから採取）
enum Palette {
    static let background = Color(hex: 0xA6A6A6)
    static let backgroundText = Color(hex: 0xBFBFBF)
    static let frame = Color(hex: 0x595959)
    static let plate = Color(hex: 0xD9D9D9)
    static let nameText = Color(hex: 0x404040)

    static let redDark = Color(hex: 0xC00000)
    static let redLight = Color(hex: 0xFF0000)
    static let redMouth = Color(hex: 0xFBE3D6)

    static let blueDark = Color(hex: 0x156082)
    static let blueLight = Color(hex: 0x00B0F0)
    static let blueMouth = Color(hex: 0xCAEEFB)
}

/// 対戦画面の背景・台・ゴールをコードで描く（動かない部分）。
/// 座標はすべて盤面座標（900 x 1300）。画面サイズに合わせて拡大縮小して描く。
struct GameTableView: View {
    var body: some View {
        Canvas { context, size in
            let space = BoardSpace(container: size, design: Board.size)
            guard space.scale > 0 else { return }
            GameTableArt(space: space).draw(in: &context, size: size)
        }
        .allowsHitTesting(false)
    }
}

private struct GameTableArt {
    let space: BoardSpace

    /// 盤面座標のパスを画面座標へ
    private func p(_ path: Path) -> Path { path.applying(space.transform) }
    private func s(_ v: CGFloat) -> CGFloat { space.length(v) }

    /// 上下対称の部品用：センターラインを軸に反転
    private func mirrored(_ path: Path) -> Path {
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: Board.center.y * 2)
        return path.applying(flip)
    }

    private func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    private func roundedRect(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x1, y: y1, width: x2 - x1, height: y2 - y1), cornerRadius: r)
    }

    private func circle(_ r: CGFloat) -> Path {
        let c = Board.center
        return Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    func draw(in context: inout GraphicsContext, size: CGSize) {
        drawBackground(in: &context, size: size)
        drawFrame(in: &context)
        drawPlate(in: &context, stripe: Palette.redLight, flipped: false)
        drawPlate(in: &context, stripe: Palette.blueLight, flipped: true)
        drawTable(in: &context)
        drawCenterMarks(in: &context)
        drawGoal(in: &context, fill: Palette.redDark, outline: Palette.redLight,
                 mouth: Palette.redMouth, flipped: false)
        drawGoal(in: &context, fill: Palette.blueDark, outline: Palette.blueLight,
                 mouth: Palette.blueMouth, flipped: true)
    }

    // MARK: - 背景（灰色の地に "AIR HOCKEY PRO" を敷き詰める）

    private func drawBackground(in context: inout GraphicsContext, size: CGSize) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.background))

        // 規則正しいタイル模様：
        //   ・1 行に同じ間隔（period）で並べる
        //   ・行は rowHeight ごと、1 行下がるたびに period の 1/6 だけ左へずらす
        //     （6 行で一巡する斜めの模様。デザインカンプと同じ配置）
        let textWidth: CGFloat = 240     // 文字列 1 つの幅（盤面座標）
        let period: CGFloat = 265.5      // 文字列の繰り返し間隔
        let rowHeight: CGFloat = 60
        let shiftPerRow = -period / 6
        let firstRowY: CGFloat = 20      // 1 行目の文字の中心
        let firstRowX: CGFloat = 99      // 1 行目の文字列の左端

        // 端末のフォントでも幅がちょうど textWidth になるよう文字サイズを合わせる
        func resolved(_ fontSize: CGFloat) -> GraphicsContext.ResolvedText {
            context.resolve(
                Text("AIR HOCKEY PRO")
                    .font(.system(size: fontSize, weight: .bold).width(.condensed))
                    .foregroundColor(Palette.backgroundText)
            )
        }
        let unbounded = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        let probe = resolved(s(40))
        let measured = probe.measure(in: unbounded).width
        let text = measured > 0 ? resolved(s(40) * s(textWidth) / measured) : probe

        // 画面全体（盤面の外側も含む）を盤面座標で覆う
        let topLeft = space.boardPoint(.zero)
        let bottomRight = space.boardPoint(CGPoint(x: size.width, y: size.height))

        var row = Int(((topLeft.y - firstRowY) / rowHeight).rounded(.down)) - 1
        while firstRowY + CGFloat(row) * rowHeight < bottomRight.y + rowHeight {
            let y = firstRowY + CGFloat(row) * rowHeight
            // この行の文字列の開始位置のうち、画面左端より少し左のものから並べる
            let base = firstRowX + CGFloat(row) * shiftPerRow
            var x = base - (((base - topLeft.x) / period).rounded(.down) + 1) * period
            while x < bottomRight.x {
                context.draw(text, at: space.point(x, y), anchor: .leading)
                x += period
            }
            row += 1
        }
    }

    // MARK: - 八角形の外枠

    private func drawFrame(in context: inout GraphicsContext) {
        let left: CGFloat = 64.5, right: CGFloat = 834.5
        let top: CGFloat = 109.5, bottom: CGFloat = 1195.5
        let cut: CGFloat = 155
        let octagon = p(polygon([
            (left + cut, top), (right - cut, top),
            (right, top + cut), (right, bottom - cut),
            (right - cut, bottom), (left + cut, bottom),
            (left, bottom - cut), (left, top + cut),
        ]))

        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.55), radius: s(9)))
            layer.fill(octagon, with: .color(Palette.frame))
        }
        context.stroke(octagon, with: .color(.black), style: StrokeStyle(lineWidth: s(9), lineJoin: .miter))
    }

    // MARK: - 名前プレート（台の奥側の台形）

    private func drawPlate(in context: inout GraphicsContext, stripe: Color, flipped: Bool) {
        func shape(_ points: [(CGFloat, CGFloat)]) -> Path {
            let path = polygon(points)
            return p(flipped ? mirrored(path) : path)
        }

        // 灰色の台座（下端は台の下に隠れる）
        context.fill(shape([(260, 145), (639, 145), (712.5, 250), (186.5, 250)]),
                     with: .color(Palette.plate))
        // 名前を書く白い面
        context.fill(shape([(300, 153), (599, 153), (635, 212), (264, 212)]),
                     with: .color(.white))
        // 左右の斜めストライプ
        context.fill(shape([(266, 153), (291, 153), (253, 212), (228, 212)]), with: .color(stripe))
        context.fill(shape([(633, 153), (608, 153), (646, 212), (671, 212)]), with: .color(stripe))
    }

    // MARK: - 台（黒い縁・灰色のクッション・白いプレイ面）

    private func drawTable(in context: inout GraphicsContext) {
        let rim = p(roundedRect(132, 243, 767, 1062, 70))
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.5), radius: s(10)))
            layer.fill(rim, with: .color(.black))
        }
        context.fill(p(roundedRect(153, 263, 746, 1042, 50)), with: .color(Palette.plate))
        context.fill(p(roundedRect(Board.wallLeft, Board.wallTop, Board.wallRight, Board.wallBottom, 43)),
                     with: .color(.white))
    }

    // MARK: - センターラインとセンターサークル

    private func drawCenterMarks(in context: inout GraphicsContext) {
        var line = Path()
        line.move(to: CGPoint(x: 153, y: Board.center.y))
        line.addLine(to: CGPoint(x: 746, y: Board.center.y))
        context.stroke(p(line), with: .color(.black),
                       style: StrokeStyle(lineWidth: s(5), dash: [s(17.5), s(5.8)]))

        context.fill(p(circle(53.5)), with: .color(.black))
        context.fill(p(circle(49.5)), with: .color(Palette.plate))
        context.fill(p(circle(44.5)), with: .color(.white))
        context.fill(p(circle(9.5)), with: .color(Palette.plate))
        context.fill(p(circle(5)), with: .color(.black))
    }

    // MARK: - ゴール

    private func drawGoal(in context: inout GraphicsContext, fill: Color, outline: Color,
                          mouth: Color, flipped: Bool) {
        func shape(_ path: Path) -> Path { p(flipped ? mirrored(path) : path) }

        let goalLeft = Board.goalLeft - 4
        let goalRight = Board.goalRight + 4
        let body = shape(polygon([(329, 225), (570, 225), (goalRight, 262), (goalLeft, 262)]))
        context.fill(body, with: .color(fill))
        context.stroke(body, with: .color(outline), style: StrokeStyle(lineWidth: s(4), lineJoin: .round))

        // ゴールの口（クッション部分を淡い色で）
        let mouthRect = Path(CGRect(x: goalLeft, y: 262, width: goalRight - goalLeft, height: Board.wallTop - 262))
        context.fill(shape(mouthRect), with: .color(mouth))
    }
}
