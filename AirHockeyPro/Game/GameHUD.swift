import SwiftUI

// 対戦画面の表示部品（得点・名前・中断ボタン）。寸法は盤面座標（900 x 1300）。

// MARK: - 得点表示（左側の縦長カプセル。上が赤＝プレイヤー1、下が青＝プレイヤー2）
// 赤と青の間に、時間制なら残り時間（COUNTDOWN）、先取点の試合なら何点先取か（POINT）を出す。

struct ScoreBoard: View {
    /// 得点の間に出す情報
    enum Info: Equatable {
        /// 先取点の試合：何点先取か
        case points(Int)
        /// 時間制：残り秒数。overtime は時間切れ同点からの延長戦
        case countdown(seconds: Int, overtime: Bool)
    }

    let score1: Int
    let score2: Int
    let info: Info
    let space: BoardSpace

    static let size = CGSize(width: 113, height: 543)
    private static let padding: CGFloat = 11
    private static let spacing: CGFloat = 15
    /// 情報欄の白い枠の幅と、ラベル（POINT など）の欄の幅
    private static let boxWidth: CGFloat = 62
    private static let labelWidth: CGFloat = size.width - padding * 2 - boxWidth

    /// ラベルの欄（幅 labelWidth、内側の余白の右）の中央から、
    /// カプセルの外側の縁〜白い枠の黒い帯の中央までのずれ
    private static let labelStripCenterOffset: CGFloat = -padding / 2

    /// 情報欄の高さ（残り時間は 4 桁ぶん長い）
    private var infoHeight: CGFloat {
        switch info {
        case .points: return 71
        case .countdown: return 132
        }
    }

    var body: some View {
        VStack(spacing: space.length(Self.spacing)) {
            pill(score: score1, color: Palette.redDark)
            infoRow
                .frame(height: space.length(infoHeight))
            pill(score: score2, color: Palette.blueDark)
        }
        .padding(space.length(Self.padding))
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
        .background(Capsule().fill(.black))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func pill(score: Int, color: Color) -> some View {
        Capsule()
            .fill(color)
            .overlay(SevenSegmentNumber(value: score, space: space))
            // 得点が入ったら弾むように大きくなって光る
            .keyframeAnimator(initialValue: CGFloat(1), trigger: score) { content, scale in
                content
                    .scaleEffect(scale)
                    .brightness(Double(scale - 1) * 1.2)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(1.3, duration: 0.14)
                    SpringKeyframe(1, duration: 0.55, spring: .bouncy)
                }
            }
    }

    // MARK: 情報欄（ラベル + 白い枠の数字）

    private var infoRow: some View {
        HStack(spacing: 0) {
            // 寝かせる前の長さを情報欄の高さに収め、長いラベルは文字を縮める。
            // 位置は黒い縁の外側から白い枠までの黒い帯の中央
            CenteredText(text: label, font: AppFont.teko(size: space.length(30)), color: .white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: space.length(infoHeight - 10), height: space.length(44))
                .rotationEffect(.degrees(-90))
                .frame(width: space.length(Self.labelWidth))
                .offset(x: space.length(Self.labelStripCenterOffset))

            RoundedRectangle(cornerRadius: space.length(7))
                .fill(.white)
                .overlay(infoDigits)
                .frame(width: space.length(Self.boxWidth))
        }
    }

    private var label: String {
        switch info {
        case .points: return "POINT"
        case .countdown(_, let overtime): return overtime ? "OVERTIME" : "COUNTDOWN"
        }
    }

    /// 白い枠の中の表示。得点と同じく反時計回りに 90° 寝かせる（上の位ほど下）
    @ViewBuilder
    private var infoDigits: some View {
        let digit = LCDDigit.size
        let gap: CGFloat = 2.5
        switch info {
        case .points(let target):
            // 得点の 7 セグと見分けやすいよう、先取点は太い文字で出す（白い枠の中央）
            CenteredText(text: "\(target)", font: AppFont.teko(size: space.length(64), weight: 600))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: space.length(62), height: space.length(92))
                .rotationEffect(.degrees(-90))

        case .countdown(let seconds, let overtime):
            // 延長戦と残り 10 秒からは赤
            let color = overtime || seconds <= 10 ? Palette.redDark : Color.black
            let shown = overtime ? 0 : max(0, min(seconds, 99 * 60 + 59))
            let minutes = shown / 60, rest = shown % 60
            let colonWidth: CGFloat = 10
            HStack(spacing: space.length(gap)) {
                LCDDigit(digit: minutes / 10, color: color, space: space)
                LCDDigit(digit: minutes % 10, color: color, space: space)
                VStack(spacing: space.length(12)) {
                    Circle().fill(color)
                    Circle().fill(color)
                }
                .frame(width: space.length(4.5), height: space.length(21))
                .frame(width: space.length(colonWidth))
                LCDDigit(digit: rest / 10, color: color, space: space)
                LCDDigit(digit: rest % 10, color: color, space: space)
            }
            .frame(width: space.length(digit.width * 4 + colonWidth + gap * 4), height: space.length(digit.height))
            .rotationEffect(.degrees(-90))
        }
    }

    private var accessibilityText: String {
        let score = "得点 \(score1) 対 \(score2)"
        switch info {
        case .points(let target):
            return "\(score)、\(target) 点先取"
        case .countdown(let seconds, let overtime):
            return overtime ? "\(score)、延長戦" : "\(score)、残り \(seconds) 秒"
        }
    }
}

/// 白い枠の中の 7 セグメント数字（残り時間）。
/// 得点の数字と同じく、消灯中のセグメントも薄いグレーで描き、その上に点灯中のセグメントを重ねる
struct LCDDigit: View {
    let digit: Int
    let color: Color
    let space: BoardSpace

    /// 寝かせる前の 1 桁の大きさ（盤面座標）
    static let size = CGSize(width: 22.5, height: 41)

    var body: some View {
        ZStack {
            SevenSegmentShape(lit: Set(0..<7)).fill(.black.opacity(0.1))
            SevenSegmentShape(lit: SevenSegmentShape.segments(for: digit)).fill(color)
        }
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
    }
}

// MARK: - 画面中央の知らせ（GOAL! / 延長戦 / TIME UP）

struct MatchBanner: View {
    let title: String
    let subtitle: String?
    let color: Color
    let space: BoardSpace

    var body: some View {
        VStack(spacing: space.length(4)) {
            Text(title)
                .font(.system(size: space.length(110), weight: .black).width(.condensed).italic())
                .foregroundStyle(color)
                .shadow(color: .black.opacity(0.7), radius: space.length(4), x: space.length(3), y: space.length(3))
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: space.length(32), weight: .bold).width(.condensed))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: space.length(520))
        .padding(.vertical, space.length(18))
        .background(
            RoundedRectangle(cornerRadius: space.length(30))
                .fill(.black.opacity(0.6))
        )
        .allowsHitTesting(false)
    }
}

/// スロー再生中の表示
struct ReplayLabel: View {
    let space: BoardSpace

    var body: some View {
        HStack(spacing: space.length(10)) {
            Circle().fill(Palette.redLight).frame(width: space.length(16), height: space.length(16))
            Text("REPLAY")
                .font(.system(size: space.length(34), weight: .black).width(.condensed).italic())
            Text("タップでスキップ")
                .font(.system(size: space.length(20), weight: .bold))
                .opacity(0.8)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, space.length(22))
        .padding(.vertical, space.length(10))
        .background(Capsule().fill(.black.opacity(0.6)))
        .fixedSize()
        .allowsHitTesting(false)
    }
}

// MARK: - 画面の揺れ

/// animatableData が 1 増えるあいだに 1 回、だんだん弱まりながら揺れる
struct ShakeEffect: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let progress = animatableData - animatableData.rounded(.down)
        let decay = 1 - progress
        let x = amount * decay * sin(progress * .pi * 8)
        let y = amount * decay * 0.6 * sin(progress * .pi * 6)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: y))
    }
}

/// 2 桁の 7 セグメント数字。消灯中のセグメントもうっすら表示する。
/// デザインに合わせて数字を横向き（反時計回りに 90°）に寝かせ、
/// 十の位を下・一の位を上に並べる。盤面の右側から読む向き。
struct SevenSegmentNumber: View {
    let value: Int
    let space: BoardSpace

    /// 寝かせる前の 1 桁の大きさ（盤面座標）
    static let digitSize = CGSize(width: 29, height: 61)
    static let digitSpacing: CGFloat = 10

    var body: some View {
        let clamped = max(0, min(value, 99))
        let width = Self.digitSize.width * 2 + Self.digitSpacing
        HStack(spacing: space.length(Self.digitSpacing)) {
            SevenSegmentDigit(digit: clamped >= 10 ? clamped / 10 : nil)
            SevenSegmentDigit(digit: clamped % 10)
        }
        .frame(width: space.length(width), height: space.length(Self.digitSize.height))
        .rotationEffect(.degrees(-90))
    }
}

struct SevenSegmentDigit: View {
    /// nil は全消灯
    let digit: Int?

    var body: some View {
        ZStack {
            SevenSegmentShape(lit: Set(0..<7)).fill(.white.opacity(0.14))
            SevenSegmentShape(lit: SevenSegmentShape.segments(for: digit)).fill(.white)
        }
        .aspectRatio(SevenSegmentNumber.digitSize.width / SevenSegmentNumber.digitSize.height,
                     contentMode: .fit)
    }
}

/// セグメント番号: 0=上 1=右上 2=右下 3=下 4=左下 5=左上 6=中央
struct SevenSegmentShape: Shape {
    let lit: Set<Int>

    static func segments(for digit: Int?) -> Set<Int> {
        guard let digit else { return [] }
        switch digit {
        case 0: return [0, 1, 2, 3, 4, 5]
        case 1: return [1, 2]
        case 2: return [0, 1, 6, 4, 3]
        case 3: return [0, 1, 6, 2, 3]
        case 4: return [5, 6, 1, 2]
        case 5: return [0, 5, 6, 2, 3]
        case 6: return [0, 5, 6, 4, 2, 3]
        case 7: return [0, 1, 2]
        case 8: return [0, 1, 2, 3, 4, 5, 6]
        case 9: return [0, 1, 2, 3, 5, 6]
        default: return []
        }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let t = w * 0.17          // セグメントの太さ
        let gap = t * 0.35        // 継ぎ目のすき間
        let r = t / 2

        func bar(_ x: CGFloat, _ y: CGFloat, _ bw: CGFloat, _ bh: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x, y: rect.minY + y, width: bw, height: bh)
        }

        let horizontalWidth = w - 2 * (t / 2 + gap)
        let verticalHeight = h / 2 - t / 2 - 2 * gap
        let rects: [Int: CGRect] = [
            0: bar(t / 2 + gap, 0, horizontalWidth, t),
            6: bar(t / 2 + gap, h / 2 - t / 2, horizontalWidth, t),
            3: bar(t / 2 + gap, h - t, horizontalWidth, t),
            5: bar(0, t / 2 + gap, t, verticalHeight),
            1: bar(w - t, t / 2 + gap, t, verticalHeight),
            4: bar(0, h / 2 + gap, t, verticalHeight),
            2: bar(w - t, h / 2 + gap, t, verticalHeight),
        ]

        var path = Path()
        for index in lit.sorted() {
            if let segment = rects[index] {
                path.addRoundedRect(in: segment, cornerSize: CGSize(width: r, height: r))
            }
        }
        return path
    }
}

// MARK: - 中断ボタン（白い丸に黒い縁と一時停止マーク）

struct PauseCircleButton: View {
    let space: BoardSpace
    let action: () -> Void

    static let diameter: CGFloat = 112

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(.black)
                Circle().fill(.white).padding(space.length(10))
                HStack(spacing: space.length(9)) {
                    Capsule().fill(.black).frame(width: space.length(10), height: space.length(40))
                    Capsule().fill(.black).frame(width: space.length(10), height: space.length(40))
                }
            }
        }
        .buttonStyle(PressScaleStyle())
        .frame(width: space.length(Self.diameter), height: space.length(Self.diameter))
        .contentShape(Circle())
        .accessibilityLabel("一時停止")
    }
}

private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

// MARK: - 名前（プレートの白い面に表示）

struct PlayerNameLabel: View {
    let name: String
    let space: BoardSpace

    var body: some View {
        // プレートの白い面の中央にそろえる
        CenteredText(text: name, font: AppFont.teko(size: space.length(48)), color: Palette.nameText)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(width: space.length(290), height: space.length(80))
            .allowsHitTesting(false)
    }
}
