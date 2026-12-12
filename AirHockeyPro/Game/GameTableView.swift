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

/// 対戦画面の地（台の後ろ）：暗い地に、上の赤の陣地からは赤、下の青の陣地からは青がにじみ、
/// センターラインの延長に細い光が横切る。にじんだ色はゆっくり呼吸する（5 秒ほどで明るく・暗く）。
/// 台が揺れても地は揺らさない（GameScreen で揺れるビューの外に置く）
struct PlayBackground: View {
    @State private var isBright = false

    var body: some View {
        ZStack {
            Canvas { context, size in
                let space = BoardSpace(container: size, design: Board.size)
                guard space.scale > 0 else { return }
                let full = Path(CGRect(origin: .zero, size: size))
                context.fill(full, with: .linearGradient(
                    Gradient(stops: [.init(color: Color(hex: 0x2A1414), location: 0),
                                     .init(color: Color(hex: 0x161616), location: 0.5),
                                     .init(color: Color(hex: 0x101C24), location: 1)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                ArenaBackground.drawHatch(in: &context, size: size, space: space, opacity: 0.03)
            }
            // 赤と青のにじみ（ここだけ不透明度を変えて呼吸させる）
            Canvas { context, size in
                let space = BoardSpace(container: size, design: Board.size)
                guard space.scale > 0 else { return }
                let full = Path(CGRect(origin: .zero, size: size))
                func glow(_ x: CGFloat, _ y: CGFloat, _ color: Color, _ alpha: Double) {
                    context.fill(full, with: .radialGradient(
                        Gradient(colors: [color.opacity(alpha), color.opacity(0)]),
                        center: space.point(x, y), startRadius: 0, endRadius: space.length(760)))
                }
                glow(450, -80, Palette.redDark, 0.55)
                glow(450, 1380, Palette.blueDark, 0.7)
            }
            .opacity(isBright ? 1 : 0.7)
            .animation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: isBright)
            // センターラインの延長の細い光（画面の端で消える）
            Canvas { context, size in
                let space = BoardSpace(container: size, design: Board.size)
                guard space.scale > 0 else { return }
                let y = space.point(0, Board.center.y).y
                let height = space.length(5)
                context.fill(Path(CGRect(x: 0, y: y - height / 2, width: size.width, height: height)),
                             with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.22), .white.opacity(0)]),
                                                   startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            }
        }
        .allowsHitTesting(false)
        .onAppear { isBright = true }
    }
}

/// 対戦画面の台・ゴールをコードで描く（動かない部分。地は PlayBackground）。
/// 座標はすべて盤面座標（900 x 1300）。画面サイズに合わせて拡大縮小して描く。
struct GameTableView: View {
    /// 右上の角に中断ボタンの台を描くか（CPU 対戦では上側の中断ボタンがないので false）
    var showsTopPauseBase = true

    var body: some View {
        Canvas { context, size in
            let space = BoardSpace(container: size, design: Board.size)
            guard space.scale > 0 else { return }
            BoardArt(space: space, topRightButtonBase: showsTopPauseBase, bottomLeftButtonBase: true)
                .drawGameTable(in: &context, size: size)
        }
        .allowsHitTesting(false)
    }
}

/// 中断ボタンの位置（盤面座標）。八角形の右上と左下の角に置く
enum PauseButtonPosition {
    static let top = CGPoint(x: 767.5, y: 180.5)      // 上側（赤）のプレイヤー用
    static let bottom = CGPoint(x: 136.5, y: 1125.5)  // 下側（青）のプレイヤー用
}

/// 対戦画面と、同じ世界観のほかの画面（初期・結果・履歴）で共通の描画。座標は盤面座標
struct BoardArt {
    let space: BoardSpace
    /// 右上・左下の角を、丸いボタンの台（外側の角が丸い）にするか
    var topRightButtonBase = false
    var bottomLeftButtonBase = false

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

    /// 台まわり（外枠・名前プレート・台・ゴール）。地は PlayBackground が後ろに描く
    func drawGameTable(in context: inout GraphicsContext, size: CGSize) {
        drawFrame(in: &context)
        drawPlate(in: &context, stripe: Palette.redLight, flipped: false)
        drawPlate(in: &context, stripe: Palette.blueLight, flipped: true)
        drawTable(in: &context)
        drawCenterLine(in: &context)
        drawCenterCircle(in: &context)
        drawGoal(in: &context, fill: Palette.redDark, outline: Palette.redLight,
                 mouth: Palette.redMouth, flipped: false)
        drawGoal(in: &context, fill: Palette.blueDark, outline: Palette.blueLight,
                 mouth: Palette.blueMouth, flipped: true)
    }

    // MARK: - 八角形の外枠

    func drawFrame(in context: inout GraphicsContext) {
        let left: CGFloat = 64.5, right: CGFloat = 834.5
        let top: CGFloat = 109.5, bottom: CGFloat = 1195.5
        let cut: CGFloat = 155

        drawCornerBases(in: &context, left: left, right: right, top: top, bottom: bottom, cut: cut)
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

    /// 八角形の切り欠いた角の後ろを黒で埋める。
    /// 中断ボタンを置く角（右上・左下）は外側の角を丸くした台にする。
    /// 内側は八角形の後ろに隠れるよう、角を切り始める位置より少し内側まで描く
    private func drawCornerBases(in context: inout GraphicsContext,
                                 left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat, cut: CGFloat) {
        let hidden: CGFloat = 10
        let radius: CGFloat = 60

        func base(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat,
                  radii: RectangleCornerRadii = RectangleCornerRadii()) -> Path {
            let rect = CGRect(x: x1, y: y1, width: x2 - x1, height: y2 - y1)
            return p(UnevenRoundedRectangle(cornerRadii: radii, style: .circular).path(in: rect))
        }

        var bases: [Path] = [
            // 左上・右下：四角
            base(75.5, 125.5, left + cut + hidden, top + cut + hidden),
            base(right - cut - hidden, bottom - cut - hidden, 826.5, 1177.5),
        ]
        if bottomLeftButtonBase {
            // 左下：中断ボタンなどの台
            bases.append(base(70.5, bottom - cut - hidden, left + cut + hidden, 1189.5,
                              radii: RectangleCornerRadii(bottomLeading: radius)))
        } else {
            bases.append(base(75.5, bottom - cut - hidden, left + cut + hidden, 1177.5))
        }
        if topRightButtonBase {
            // 右上：中断ボタンの台
            bases.append(base(right - cut - hidden, 115.5, 831.5, top + cut + hidden,
                              radii: RectangleCornerRadii(topTrailing: radius)))
        } else {
            // CPU 対戦：左上と同じ四角
            bases.append(base(right - cut - hidden, 125.5, 823.5, top + cut + hidden))
        }

        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.55), radius: s(9)))
            for path in bases {
                layer.fill(path, with: .color(.black))
            }
        }
    }

    // MARK: - 名前プレート（台の奥側の台形）

    /// rightStripe を渡すと右のストライプだけ別の色にする
    func drawPlate(in context: inout GraphicsContext, stripe: Color, rightStripe: Color? = nil, flipped: Bool) {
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
        context.fill(shape([(633, 153), (608, 153), (646, 212), (671, 212)]), with: .color(rightStripe ?? stripe))
    }

    // MARK: - 台（黒い縁・灰色のクッション・白いプレイ面）

    func drawTable(in context: inout GraphicsContext) {
        let rim = p(roundedRect(132, 243, 767, 1062, 70))
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.5), radius: s(10)))
            layer.fill(rim, with: .color(.black))
        }
        context.fill(p(roundedRect(153, 263, 746, 1042, 50)), with: .color(Palette.plate))
        context.fill(p(roundedRect(Board.playLeft, Board.playTop, Board.playRight, Board.playBottom, 43)),
                     with: .color(.white))
    }

    // MARK: - センターラインとセンターサークル

    func drawCenterLine(in context: inout GraphicsContext) {
        var line = Path()
        line.move(to: CGPoint(x: 153, y: Board.center.y))
        line.addLine(to: CGPoint(x: 746, y: Board.center.y))
        context.stroke(p(line), with: .color(.black),
                       style: StrokeStyle(lineWidth: s(5), dash: [s(17.5), s(5.8)]))
    }

    func drawCenterCircle(in context: inout GraphicsContext) {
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
        let mouthRect = Path(CGRect(x: goalLeft, y: 262, width: goalRight - goalLeft, height: Board.playTop - 262))
        context.fill(shape(mouthRect), with: .color(mouth))
    }
}
