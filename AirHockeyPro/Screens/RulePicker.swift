import SwiftUI

// 初期画面のルール選び。
// 閉じているときは、いまのルールを 7 セグの値・見出し・図・一文で説明するカード（RuleCard）。
// 押すと、その上にパネル（RuleMenu）が開き、先取（5・7・10）と時間制（0:30・1:00・1:30）、デュースを選ぶ。

/// 数字と「:」を 7 セグで出す（"10"、"1:30" など）
struct SevenSegmentText: View {
    let text: String
    /// 数字の高さ（盤面座標）
    let height: CGFloat
    var color: Color = .white
    let space: BoardSpace

    var body: some View {
        let h = space.length(height)
        let digitWidth = h * SevenSegmentNumber.digitSize.width / SevenSegmentNumber.digitSize.height
        HStack(spacing: h * SevenSegmentNumber.digitSpacing / SevenSegmentNumber.digitSize.height) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, character in
                if character == ":" {
                    VStack(spacing: h * 0.4 - h * 0.17) {
                        Circle().fill(color).frame(width: h * 0.17, height: h * 0.17)
                        Circle().fill(color).frame(width: h * 0.17, height: h * 0.17)
                    }
                    .frame(width: h * 0.24, height: h)
                } else {
                    SevenSegmentDigit(digit: character.wholeNumberValue, color: color)
                        .frame(width: digitWidth, height: h)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 閉じた状態のカード

struct RuleCard: View {
    let rules: MatchRules
    let isOpen: Bool
    let space: BoardSpace
    let action: () -> Void

    static let size = CGSize(width: 820, height: 190)

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: space.length(40)).fill(.black)
                    .shadow(color: .black.opacity(0.55), radius: space.length(9), y: space.length(4))
                RoundedRectangle(cornerRadius: space.length(30)).fill(Color(hex: 0x262626))
                    .padding(space.length(10))
                valueWindow
                headline
                illustration
                caption
                chevron
            }
            .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("ルール：\(summary(for: rules))")
        .accessibilityHint("押すとルールを選べます")
    }

    private var isTimed: Bool { rules.targetScore == nil }

    /// カードの中の位置（カードの左上からの盤面座標）
    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: space.length(x), y: space.length(y))
    }

    /// 左：値の 7 セグの窓
    private var valueWindow: some View {
        ZStack {
            RoundedRectangle(cornerRadius: space.length(24)).fill(Color(hex: 0x0E0E0E))
            SevenSegmentText(text: rules.length.clockText, height: isTimed ? 62 : 72, space: space)
                .offset(y: space.length(-12))
            CenteredText(text: isTimed ? "TIME LIMIT" : "POINTS",
                         font: AppFont.teko(size: space.length(26), weight: 600), color: Palette.background)
                .fixedSize()
                .offset(y: space.length(51))
        }
        .frame(width: space.length(210), height: space.length(146))
        .position(at(127, 95))
    }

    private var headline: some View {
        CenteredText(text: isTimed ? "BEAT THE CLOCK" : "FIRST TO \(rules.targetScore ?? 0)",
                     font: AppFont.teko(size: space.length(52), weight: 700), color: .white)
            .lineLimit(1)
            .frame(width: space.length(420), alignment: .leading)
            .position(at(262 + 210, 54))
    }

    /// 中：先取ならパックの粒（最後の 1 点を白く）、時間制なら時間のバーとその先の延長戦
    @ViewBuilder
    private var illustration: some View {
        if let target = rules.targetScore {
            let gap = min(34, 380 / CGFloat(target))
            let r = min(12, gap * 0.38)
            HStack(spacing: space.length(gap - r * 2)) {
                ForEach(0..<target, id: \.self) { i in
                    Circle()
                        .fill(i == target - 1 ? Color.white : Palette.backgroundText)
                        .overlay(Circle().fill(.black.opacity(0.25)).padding(space.length(r * 0.45)))
                        .frame(width: space.length(r * 2), height: space.length(r * 2))
                }
                if rules.deuce {
                    CenteredText(text: "DEUCE", font: AppFont.teko(size: space.length(28), weight: 700), color: .black)
                        .fixedSize()
                        .frame(width: space.length(96), height: space.length(34))
                        .background(Capsule().fill(.white))
                        .padding(.leading, space.length(8))
                }
            }
            .frame(width: space.length(480), alignment: .leading)
            .position(at(262 + 240, 109))
        } else {
            HStack(spacing: space.length(8)) {
                Capsule().fill(Palette.backgroundText)
                    .frame(width: space.length(300), height: space.length(24))
                CenteredText(text: "SUDDEN", font: AppFont.teko(size: space.length(22), weight: 700), color: .white)
                    .fixedSize()
                    .frame(width: space.length(84), height: space.length(24))
                    .background(Capsule().fill(Palette.redLight))
            }
            .frame(width: space.length(480), alignment: .leading)
            .position(at(262 + 240, 109))
        }
    }

    private var caption: some View {
        Text(summary(for: rules))
            .font(Font(AppFont.japanese(size: space.length(22)) as CTFont))
            .foregroundStyle(Palette.backgroundText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: space.length(470), alignment: .leading)
            .position(at(262 + 235, 148))
    }

    private func summary(for rules: MatchRules) -> String {
        guard let target = rules.targetScore else {
            return "\(rules.length.clockText) で多いほうの勝ち。同点なら次の 1 点で決着"
        }
        return rules.deuce ? "\(target - 1) 対 \(target - 1) からは 2 点差をつけたほうが勝ち"
                           : "先に \(target) 点取ったほうが勝ち"
    }

    /// 右：開くボタン
    private var chevron: some View {
        ZStack {
            CenteredText(text: "RULE", font: AppFont.teko(size: space.length(22), weight: 600), color: Palette.background)
                .fixedSize()
                .offset(y: space.length(-65))
            Circle().fill(isOpen ? Color.white : Palette.frame)
                .frame(width: space.length(68), height: space.length(68))
            Image(systemName: "chevron.down")
                .font(.system(size: space.length(28), weight: .heavy))
                .foregroundStyle(isOpen ? Color.black : Color.white)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
        }
        .position(at(758, 95))
    }
}

// MARK: - 開いた状態のパネル

struct RuleMenu: View {
    @Binding var length: MatchLength
    @Binding var deuce: Bool
    let space: BoardSpace
    /// 長さを選んだら閉じる
    let onSelect: () -> Void

    static let size = CGSize(width: 820, height: 380)

    private var isTimed: Bool { length.targetScore == nil }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: space.length(40)).fill(.black)
                .shadow(color: .black.opacity(0.7), radius: space.length(15))
            RoundedRectangle(cornerRadius: space.length(30)).fill(Color(hex: 0x262626))
                .padding(space.length(10))

            row(y: 82, title: "POINTS", subtitle: "先取", options: MatchLength.pointCases)
            row(y: 212, title: "TIME", subtitle: "時間制", options: MatchLength.timeCases)

            Rectangle().fill(.white.opacity(0.08))
                .frame(width: space.length(Self.size.width - 80), height: space.length(2))
                .position(at(Self.size.width / 2, 266))
            deuceRow
        }
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
        // パネルの中を押しても閉じないように
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: space.length(x), y: space.length(y))
    }

    private func rowLabel(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: space.length(2)) {
            CenteredText(text: title, font: AppFont.teko(size: space.length(34), weight: 700), color: .white)
                .fixedSize()
            Text(subtitle)
                .font(Font(AppFont.japanese(size: space.length(18)) as CTFont))
                .foregroundStyle(Palette.background)
        }
        .frame(width: space.length(180), alignment: .leading)
    }

    private func row(y: CGFloat, title: String, subtitle: String, options: [MatchLength]) -> some View {
        HStack(spacing: 0) {
            rowLabel(title, subtitle)
                .padding(.leading, space.length(44))
                .frame(width: space.length(250), alignment: .leading)
            HStack(spacing: space.length(18)) {
                ForEach(options) { option in
                    tile(option)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: space.length(Self.size.width))
        .position(at(Self.size.width / 2, y + 14))
    }

    private func tile(_ option: MatchLength) -> some View {
        let selected = option == length
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                length = option
            }
            onSelect()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: space.length(26)).fill(selected ? Color.white : .black)
                if !selected {
                    RoundedRectangle(cornerRadius: space.length(20)).fill(Color(hex: 0x141414))
                        .padding(space.length(6))
                }
                SevenSegmentText(text: option.clockText, height: option.targetScore == nil ? 48 : 56,
                                 color: selected ? .black : .white, space: space)
            }
            .frame(width: space.length(160), height: space.length(104))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(option.targetScore.map { "\($0)点先取" } ?? "\(option.clockText) の時間制")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var deuceRow: some View {
        HStack(spacing: space.length(20)) {
            CenteredText(text: "DEUCE", font: AppFont.teko(size: space.length(34), weight: 700), color: .white)
                .fixedSize()
            Text("あと 1 点同士から 2 点差まで（先取のとき）")
                .font(Font(AppFont.japanese(size: space.length(18)) as CTFont))
                .foregroundStyle(Palette.background)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { deuce.toggle() }
            } label: {
                Capsule().fill(deuce && !isTimed ? Palette.redLight : Palette.frame)
                    .frame(width: space.length(112), height: space.length(56))
                    .overlay(
                        Circle().fill(.white)
                            .frame(width: space.length(44), height: space.length(44))
                            .offset(x: space.length(deuce && !isTimed ? 28 : -28))
                    )
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(isTimed)
            .opacity(isTimed ? 0.3 : 1)
            .accessibilityLabel("デュース")
            .accessibilityValue(deuce ? "オン" : "オフ")
        }
        .padding(.horizontal, space.length(44))
        .frame(width: space.length(Self.size.width))
        .position(at(Self.size.width / 2, 318))
    }
}
