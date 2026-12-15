import SwiftUI

// 初期・結果・履歴画面で共通の部品。
// 背景と配置は対戦画面とは別の新しいもの（暗い地に赤と青の斜めの帯。プレイヤーも左右から差し込む斜めの帯で見せる）。
// 部品のデザインは対戦画面にそろえる：名前の欄（プレートと同じ斜めのストライプ）、黒いカプセルに白い枠の選択肢、
// 黒い縁の赤・青、7 セグの数字、丸いボタン、Teko の文字。寸法は 900 x 1300 の座標で、画面に合わせて拡大縮小する。

/// 新しい背景の上に、画面ごとの部品を重ねる
struct ArenaScreen<Content: View>: View {
    @ViewBuilder let content: (BoardSpace) -> Content

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: Board.size)
            ZStack(alignment: .topLeading) {
                ArenaBackground()
                content(space)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .ignoresSafeArea(.keyboard)
    }
}

/// 暗い地に細い斜線の模様と、左上に赤・右下に青の斜めの帯（名前プレートのストライプと同じ傾き）
struct ArenaBackground: View {
    /// 斜めの傾き（横 / 縦）。名前プレートのストライプと同じ
    static let slant: CGFloat = 25.0 / 59.0

    /// 細い斜線（画面全体）。対戦画面の地（PlayBackground）でも使う
    static func drawHatch(in context: inout GraphicsContext, size: CGSize, space: BoardSpace, opacity: Double = 0.035) {
        let step = space.length(26)
        guard step > 0 else { return }
        var hatch = Path()
        var x = -size.height * slant
        while x < size.width {
            hatch.move(to: CGPoint(x: x, y: size.height))
            hatch.addLine(to: CGPoint(x: x + size.height * slant, y: 0))
            x += step
        }
        context.stroke(hatch, with: .color(.white.opacity(opacity)), lineWidth: space.length(2))
    }

    var body: some View {
        Canvas { context, size in
            let space = BoardSpace(container: size, design: Board.size)
            guard space.scale > 0 else { return }
            let full = Path(CGRect(origin: .zero, size: size))
            context.fill(full, with: .linearGradient(Gradient(colors: [Color(hex: 0x2E2E2E), Color(hex: 0x141414)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

            Self.drawHatch(in: &context, size: size, space: space)

            // 斜めの帯：盤面座標で y1 の高さで左端が x0、幅 w。上へ行くほど右へずれる
            func band(x0: CGFloat, y0: CGFloat, y1: CGFloat, width w: CGFloat, color: Color) {
                // 画面の外まで伸ばす
                let top = min(y0, space.boardPoint(.zero).y - 10)
                let bottom = max(y1, space.boardPoint(CGPoint(x: 0, y: size.height)).y + 10)
                func xAt(_ y: CGFloat) -> CGFloat { x0 + (y1 - y) * Self.slant }
                var p = Path()
                p.addLines([space.point(xAt(top), top), space.point(xAt(top) + w, top),
                            space.point(xAt(bottom) + w, bottom), space.point(xAt(bottom), bottom)])
                p.closeSubpath()
                // 帯は決めた高さの範囲だけに描く
                let clip = Path(CGRect(x: 0, y: space.point(0, y0).y, width: size.width,
                                       height: space.length(y1 - y0)))
                var layer = context
                layer.clip(to: clip)
                layer.fill(p, with: .color(color))
            }
            band(x0: -330, y0: -200, y1: 520, width: 150, color: Palette.redDark)
            band(x0: -130, y0: -200, y1: 520, width: 26, color: Palette.redLight)
            band(x0: 760, y0: 780, y1: 1500, width: 150, color: Palette.blueDark)
            band(x0: 700, y0: 780, y1: 1500, width: 26, color: Palette.blueLight)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// 画面の題名（太い Teko の白い文字）
struct ScreenTitle: View {
    let text: String
    let space: BoardSpace

    var body: some View {
        CenteredText(text: text, font: AppFont.teko(size: space.length(104), weight: 700), color: .white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: space.length(760))
            .shadow(color: .black.opacity(0.6), radius: space.length(6), y: space.length(4))
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - 斜めの帯

/// 画面の端から差し込む斜めの帯（黒い縁の中を赤・青で塗り、上側に薄い光沢）。
/// 端は画面の外まで伸ばし、差し込む先の端は名前プレートのストライプと同じ傾きで切る。
/// content は帯の中に描くもの（盤面座標で .position して置く）。帯の形で切り抜く
struct SlantedBand<Content: View>: View {
    /// 帯の上下（盤面座標）
    let top: CGFloat
    let bottom: CGFloat
    /// true なら左の画面の外から右へ（切り口は右、x = 860 あたり）。false なら右から左へ（切り口は x = 40 あたり）
    let fromLeft: Bool
    let color: Color
    var dimmed = false
    let space: BoardSpace
    @ViewBuilder var content: () -> Content

    /// 黒い縁の太さ
    static var rim: CGFloat { 10 }

    var body: some View {
        let outer = polygon(inset: 0)
        let inner = polygon(inset: Self.rim)
        ZStack(alignment: .topLeading) {
            PolygonShape(points: outer).fill(.black)
                .shadow(color: .black.opacity(0.6), radius: space.length(9), y: space.length(6))
            ZStack(alignment: .topLeading) {
                color
                // 上側の光沢
                Rectangle().fill(.white.opacity(0.12))
                    .frame(height: space.length((bottom - top) * 0.42))
                    .offset(y: space.point(0, top).y)
                content()
                Color.black.opacity(dimmed ? 0.55 : 0)
            }
            .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
            .mask(PolygonShape(points: inner))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        // 帯は飾り。中の色は画面いっぱいの大きさで、mask は見た目を切り抜くだけでタッチは切り抜かないので、
        // そのままだと帯より前に置いた名前の欄・強さ・？・履歴のボタンが押せなくなる。タッチは下へ通す
        .allowsHitTesting(false)
    }

    /// 帯の四隅（画面の座標）。inset だけ内側に縮めたもの
    private func polygon(inset k: CGFloat) -> [CGPoint] {
        let slant = ArenaBackground.slant
        let mid = (top + bottom) / 2
        let y1 = top + k, y2 = bottom - k
        // 切り口の辺：mid の高さで x = edge、上へ行くほど右へずれる。縁の幅は辺に直角に k
        let shift = k * (1 + slant * slant).squareRoot()
        let edge = fromLeft ? 860 - shift : 40 + shift
        func cut(_ y: CGFloat) -> CGFloat { edge + (mid - y) * slant }
        // 画面の外まで伸ばす側
        let far: CGFloat = fromLeft ? -600 : 1500
        let pts: [CGPoint] = fromLeft
            ? [CGPoint(x: far, y: y1), CGPoint(x: cut(y1), y: y1), CGPoint(x: cut(y2), y: y2), CGPoint(x: far, y: y2)]
            : [CGPoint(x: cut(y1), y: y1), CGPoint(x: far, y: y1), CGPoint(x: far, y: y2), CGPoint(x: cut(y2), y: y2)]
        return pts.map { space.point($0.x, $0.y) }
    }
}

/// 帯に薄く敷く大きな文字（1P・2P）
struct BandWatermark: View {
    let text: String
    let size: CGFloat
    let space: BoardSpace

    var body: some View {
        CenteredText(text: text, font: AppFont.teko(size: space.length(size), weight: 700),
                     color: .white.opacity(0.13))
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// 点を結んだ多角形
struct PolygonShape: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addLines(points)
        p.closeSubpath()
        return p
    }
}

/// 帯の間の「VS」
struct VersusBadge: View {
    let space: BoardSpace
    /// 直径（盤面座標）。縁や文字もこれに合わせて大きくする
    var diameter: CGFloat = 96
    /// 文字の濃さ。対戦カードの最後に VS が迫ってきて画面を埋めるとき、白い面だけが残るよう薄くする
    var letterOpacity: Double = 1

    var body: some View {
        let k = diameter / 96
        ZStack {
            Circle().fill(.black)
            Circle().fill(.white).padding(space.length(8 * k))
            CenteredText(text: "VS", font: AppFont.teko(size: space.length(50 * k), weight: 700), color: .black)
                .opacity(letterOpacity)
        }
        .frame(width: space.length(diameter), height: space.length(diameter))
        .shadow(color: .black.opacity(0.5), radius: space.length(6))
        .accessibilityHidden(true)
    }
}

// MARK: - 名前の欄

/// 名前の欄の地（長方形）。灰色の縁の中に白い面、左右の端に斜めのストライプ（対戦画面の名前プレートと同じ傾き）
struct PlateBackground: View {
    let stripe: Color

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let inset = h * 0.08
            context.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: h * 0.125),
                         with: .color(Palette.plate))
            context.fill(Path(roundedRect: CGRect(x: inset, y: inset, width: w - inset * 2, height: h - inset * 2),
                              cornerRadius: h * 0.07),
                         with: .color(.white))

            // ストライプ：下の辺で端から 0.15h〜0.42h、上の辺では 0.3h 右（右端のものは左）へずらす
            let top = inset, bottom = h - inset, shift = h * 0.3
            let a = inset + h * 0.15, b = inset + h * 0.42
            func quad(_ points: [CGPoint]) -> Path {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                return path
            }
            context.fill(quad([CGPoint(x: a + shift, y: top), CGPoint(x: b + shift, y: top),
                               CGPoint(x: b, y: bottom), CGPoint(x: a, y: bottom)]),
                         with: .color(stripe))
            context.fill(quad([CGPoint(x: w - a - shift, y: bottom), CGPoint(x: w - b - shift, y: bottom),
                               CGPoint(x: w - b, y: top), CGPoint(x: w - a, y: top)]),
                         with: .color(stripe))
        }
    }

    /// 文字を置ける幅（欄の幅 w・高さ h のとき。左右のストライプを避ける）
    static func faceWidth(width w: CGFloat, height h: CGFloat) -> CGFloat {
        w - 2 * (h * 0.08 + h * 0.6)
    }
}

/// 名前の欄に名前を出したもの
struct NamePlate: View {
    let name: String
    let stripe: Color
    let size: CGSize
    let space: BoardSpace
    /// 文字の大きさ（盤面座標）
    var fontSize: CGFloat = 53

    var body: some View {
        let w = space.length(size.width), h = space.length(size.height)
        PlateBackground(stripe: stripe)
            .frame(width: w, height: h)
            .overlay(
                FittedName(text: name, color: Palette.nameText, fontSize: space.length(fontSize),
                           width: PlateBackground.faceWidth(width: w, height: h), height: h * 0.84)
            )
    }
}

/// 名前の欄の文字。1 行に入ればそのまま、入らなければ 2 行に折り返し、それでも入らなければ小さくする
struct FittedName: View {
    let text: String
    let color: Color
    let fontSize: CGFloat
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let font = AppFont.teko(size: fontSize)
        ViewThatFits(in: .horizontal) {
            CenteredText(text: text, font: font, color: color)
                .lineLimit(1)
                .fixedSize()
            MixedText.text(text, font: font)
                .foregroundStyle(color)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.4)
                .frame(width: width, height: height)
        }
        .frame(width: width, height: height)
    }
}

// MARK: - 選択肢（黒いカプセルに並べ、選ばれたものは白い枠）

struct SegmentedChoice<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String
    let space: BoardSpace
    /// 盤面座標の大きさ
    let size: CGSize
    /// 日本語の選択肢は Murecho の太字、英数字は Teko
    var japanese = false
    /// false なら、どれも選ばれていない見た目にする（使えないときなど）
    var showsSelection = true
    var onChange: () -> Void = {}

    var body: some View {
        let pad: CGFloat = 8, gap: CGFloat = 6
        let innerHeight = size.height - pad * 2
        HStack(spacing: space.length(gap)) {
            ForEach(options, id: \.self) { option in
                let selected = showsSelection && option == selection
                Button {
                    onChange()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        selection = option
                    }
                } label: {
                    ZStack {
                        Capsule().fill(selected ? Color.white : Palette.frame)
                        if japanese {
                            Text(label(option))
                                .font(Font(AppFont.japanese(size: space.length(innerHeight * 0.45)) as CTFont))
                                .foregroundStyle(selected ? Color.black : Palette.plate)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .padding(.horizontal, space.length(6))
                        } else {
                            CenteredText(text: label(option),
                                         font: AppFont.teko(size: space.length(innerHeight * 0.72), weight: 600),
                                         color: selected ? .black : Palette.plate)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScaleButtonStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(space.length(pad))
        .frame(width: space.length(size.width), height: space.length(size.height))
        .background(Capsule().fill(.black))
    }
}

// MARK: - ボタン

/// 大きなカプセルのボタン（黒い縁の中を左右 2 色に塗り分け、太い Teko の文字）
struct BigCapsuleButton: View {
    let title: String
    let left: Color
    let right: Color
    let space: BoardSpace
    let action: () -> Void

    static let size = CGSize(width: 480, height: 112)

    var body: some View {
        Button(action: action) {
            let rim = space.length(10)
            ZStack {
                Capsule().fill(.black)
                    .shadow(color: .black.opacity(0.5), radius: space.length(7))
                ZStack {
                    left
                    // 右半分は名前プレートのストライプと同じ向きに斜めに切る
                    SlantedHalf().fill(right)
                }
                .clipShape(Capsule())
                .padding(rim)
                CenteredText(text: title, font: AppFont.teko(size: space.length(80), weight: 700), color: .white)
                    .shadow(color: .black.opacity(0.5), radius: space.length(3),
                            x: space.length(3), y: space.length(3))
            }
        }
        .buttonStyle(PressScaleButtonStyle())
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
        .accessibilityLabel(title)
    }
}

/// 右半分（境目は上がやや右に寄った斜め）。START ボタンとタイトルの PRO の札で使う
struct SlantedHalf: Shape {
    func path(in rect: CGRect) -> Path {
        let slant = rect.height * 0.2
        var p = Path()
        p.move(to: CGPoint(x: rect.midX + slant, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.midX - slant, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// 中断ボタンと同じ形の丸いボタン（白い丸に黒い縁）に記号を描く
struct CircleIconButton: View {
    let systemName: String
    let accessibilityLabel: String
    let space: BoardSpace
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(.black)
                    .shadow(color: .black.opacity(0.5), radius: space.length(6))
                Circle().fill(.white).padding(space.length(10))
                Image(systemName: systemName)
                    .font(.system(size: space.length(44), weight: .heavy))
                    .foregroundStyle(.black)
            }
        }
        .buttonStyle(PressScaleButtonStyle())
        .frame(width: space.length(PauseCircleButton.diameter), height: space.length(PauseCircleButton.diameter))
        .contentShape(Circle())
        .accessibilityLabel(accessibilityLabel)
    }
}

/// アプリのボタンの押した反応（PressFeedback）とボタン音。ほとんどのボタンはこれを使う
struct PressScaleButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = PressFeedback.pressedScale
    /// false なら押したときのボタン音を鳴らさない（押したあとに別の音を鳴らすボタン用）
    var playsSound = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(PressFeedback(isPressed: configuration.isPressed, pressedScale: pressedScale,
                                    playsSound: playsSound))
    }
}

/// ボタンを押したと分かる反応（iOS 版で追加）：押している間は少し縮んで暗くなり、
/// 離した瞬間に少し大きく弾んで白く光り、元の大きさに戻る（0.3 秒）。
/// 素早く押して縮む前に離れても、離したときの弾みと光は必ず出る。押した瞬間にボタン音も鳴らす
struct PressFeedback: ViewModifier {
    let isPressed: Bool
    var pressedScale: CGFloat = Self.pressedScale
    var playsSound = true

    static let pressedScale: CGFloat = 0.92
    /// 離したときの弾みの大きさと、白く光る強さ
    static let popScale: CGFloat = 1.06
    static let flash = 0.16

    /// 離した回数。変わるたびに弾みと光を始める
    @State private var releases = 0

    private struct Pop {
        var scale: CGFloat = 1
        var flash = 0.0
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed ? pressedScale : 1)
            .brightness(isPressed ? -0.06 : 0)
            .animation(.easeOut(duration: 0.08), value: isPressed)
            .keyframeAnimator(initialValue: Pop(), trigger: releases) { view, pop in
                view.scaleEffect(pop.scale).brightness(pop.flash)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    CubicKeyframe(Self.popScale, duration: 0.12)
                    CubicKeyframe(1, duration: 0.2)
                }
                KeyframeTrack(\.flash) {
                    LinearKeyframe(Self.flash, duration: 0.05)
                    CubicKeyframe(0, duration: 0.25)
                }
            }
            .onChange(of: isPressed) { _, pressed in
                if !pressed { releases += 1 }
            }
            .pressSound(playsSound && isPressed)
    }
}

// MARK: - 得点（黒いカプセルに赤と青、立てた 7 セグ）

/// CPU 対戦の結果画面の得点。対戦画面の得点の列を横にしたもの。
/// 勝った側の札は明るい色（濃い色と明るい色の中間）に白い縁と淡く脈打つ光、負けた側の札はやや暗い色で数字も少し薄い。
/// t は画面が出てからの時間（光は 1 秒から）
struct ScorePair: View {
    let score1: Int
    let score2: Int
    let space: BoardSpace
    var t: Double = 0

    static let size = CGSize(width: 330, height: 113)

    var body: some View {
        let player1Won = score1 > score2
        HStack(spacing: space.length(15)) {
            side(value: score1, won: player1Won,
                 bright: Color(hex: 0xE00000), dim: Color(hex: 0x730000), light: Palette.redLight)
            side(value: score2, won: !player1Won,
                 bright: Color(hex: 0x0B88B9), dim: Color(hex: 0x0D3A4E), light: Palette.blueLight)
        }
        .padding(space.length(11))
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
        .background(Capsule().fill(.black))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("得点 \(score1) 対 \(score2)")
    }

    private func side(value: Int, won: Bool, bright: Color, dim: Color, light: Color) -> some View {
        let glow = 0.5 + 0.5 * sin(max(0, t - 1.1) * 4)
        return Capsule().fill(won ? bright : dim)
            .shadow(color: won && t > 1.0 ? light : .clear, radius: space.length((10 + 8 * glow) / 2))
            .overlay {
                if won {
                    Capsule().inset(by: space.length(2))
                        .stroke(.white.opacity(0.85), lineWidth: space.length(3))
                }
            }
            .overlay(SevenSegmentNumber(value: value, space: space, upright: true,
                                        color: won ? .white : .white.opacity(0.55)))
    }
}
