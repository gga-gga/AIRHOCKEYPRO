import SwiftUI

// 対戦画面の表示部品（得点・名前・中断ボタン）。寸法は盤面座標（900 x 1300）。

// MARK: - 得点表示（左側の縦長カプセル。上が赤＝プレイヤー1、下が青＝プレイヤー2）

struct ScoreBoard: View {
    let score1: Int
    let score2: Int
    let space: BoardSpace

    static let size = CGSize(width: 113, height: 401)

    var body: some View {
        VStack(spacing: space.length(16)) {
            pill(score: score1, color: Palette.redDark)
            pill(score: score2, color: Palette.blueDark)
        }
        .padding(space.length(13))
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
        .background(Capsule().fill(.black))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("得点 \(score1) 対 \(score2)")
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
}

// MARK: - 残り時間（時間制のとき右側に出す。得点と同じく盤面の右側から読む向き）

struct TimerBoard: View {
    let seconds: Int
    let isSuddenDeath: Bool
    let space: BoardSpace

    static let size = CGSize(width: 113, height: 250)
    private static let colonWidth: CGFloat = 12
    private static let spacing: CGFloat = 6

    /// 残り 10 秒からは赤く
    private var fill: Color {
        isSuddenDeath || seconds <= 10 ? Palette.redDark : Palette.frame
    }

    var body: some View {
        ZStack {
            Capsule().fill(.black)
            Capsule().fill(fill).padding(space.length(13))

            if isSuddenDeath {
                Text("延長")
                    .font(.system(size: space.length(40), weight: .black))
                    .foregroundStyle(.white)
                    .fixedSize()
                    .rotationEffect(.degrees(-90))
            } else {
                let digit = SevenSegmentNumber.digitSize
                let width = digit.width * 3 + Self.colonWidth + Self.spacing * 3
                HStack(spacing: space.length(Self.spacing)) {
                    SevenSegmentDigit(digit: min(seconds / 60, 9))
                    colon
                    SevenSegmentDigit(digit: (seconds % 60) / 10)
                    SevenSegmentDigit(digit: seconds % 10)
                }
                .frame(width: space.length(width), height: space.length(digit.height))
                .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isSuddenDeath ? "延長戦" : "残り \(seconds) 秒")
    }

    private var colon: some View {
        VStack(spacing: space.length(14)) {
            Circle().fill(.white)
            Circle().fill(.white)
        }
        .frame(width: space.length(Self.colonWidth * 0.7), height: space.length(36))
        .frame(width: space.length(Self.colonWidth))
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
        Text(name)
            .font(.system(size: space.length(40), weight: .bold).width(.condensed))
            .foregroundStyle(Palette.nameText)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(width: space.length(290), height: space.length(56))
            .allowsHitTesting(false)
    }
}
