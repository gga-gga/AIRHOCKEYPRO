import SwiftUI

// HOME のモードとルール選び。
// START の上の設定の段（SettingsPanel）の左でモード、右でいまのルールを 7 セグの値・見出し・一文で見せる。
// ルールの側を押すと、その上にパネル（RuleMenu）が開き、先取（5・7・10）と時間制（0:30・1:00・1:30）、デュースを選ぶ。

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

// MARK: - 設定の段（左にモード、右にルール）

/// HOME の START の上に置く設定の段。左で 2 人対戦 / CPU 対戦を切り替え、
/// 右はいまのルールを 7 セグの値・見出し・一文で見せ、押すとルールのパネルが上向きに開く
struct SettingsPanel: View {
    @Binding var isCPUMode: Bool
    let rules: MatchRules
    let isRuleMenuOpen: Bool
    let space: BoardSpace
    /// モードを切り替えたとき（キーボードを閉じるなど）
    var onModeChange: () -> Void = {}
    /// ルールの側を押したとき
    let onRuleTap: () -> Void

    static let size = CGSize(width: 820, height: 210)
    /// 左右の仕切りの位置（段の左端から）
    private static let divider: CGFloat = 332

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: space.length(40)).fill(.black)
                .shadow(color: .black.opacity(0.55), radius: space.length(9), y: space.length(4))
            RoundedRectangle(cornerRadius: space.length(30)).fill(Color(hex: 0x262626))
                .padding(space.length(10))

            heading("MODE", "対戦モード", x: 40)
            SegmentedChoice(options: [false, true],
                            selection: $isCPUMode,
                            label: { $0 ? "CPU対戦" : "2人対戦" },
                            space: space,
                            size: CGSize(width: 292, height: 84),
                            japanese: true,
                            onChange: onModeChange)
                .position(at(Self.divider / 2 + 4, 127))

            Rectangle().fill(.white.opacity(0.1))
                .frame(width: space.length(2), height: space.length(Self.size.height - 56))
                .position(at(Self.divider, Self.size.height / 2))

            ruleButton
        }
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
    }

    private var isTimed: Bool { rules.targetScore == nil }

    /// 段の中の位置（段の左上からの盤面座標）
    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: space.length(x), y: space.length(y))
    }

    /// 見出し（英字）と小さな日本語の添え書き
    private func heading(_ title: String, _ subtitle: String, x: CGFloat, y: CGFloat = 44) -> some View {
        HStack(alignment: .center, spacing: space.length(10)) {
            CenteredText(text: title, font: AppFont.teko(size: space.length(30), weight: 700), color: .white)
                .fixedSize()
            Text(subtitle)
                .font(Font(AppFont.japanese(size: space.length(17)) as CTFont))
                .foregroundStyle(Palette.background)
                .fixedSize()
        }
        .frame(width: space.length(260), height: space.length(40), alignment: .leading)
        .position(at(x + 130, y))
    }

    // MARK: 右：ルール

    private static let ruleLeft: CGFloat = divider + 14
    private static let ruleRight: CGFloat = size.width - 18

    private var ruleButton: some View {
        let width = Self.ruleRight - Self.ruleLeft
        let height = Self.size.height - 36
        return Button(action: onRuleTap) {
            ZStack(alignment: .topLeading) {
                // 開いているあいだは少し明るく
                RoundedRectangle(cornerRadius: space.length(24))
                    .fill(.white.opacity(isRuleMenuOpen ? 0.08 : 0.001))
                heading("RULE", "得点・時間", x: 16, y: 26)
                valueWindow
                headline
                caption
                chevron
            }
            .frame(width: space.length(width), height: space.length(height))
        }
        .buttonStyle(PressScaleButtonStyle())
        .position(at(Self.ruleLeft + width / 2, 18 + height / 2))
        .accessibilityLabel("ルール：\(summary)")
        .accessibilityHint("押すとルールを選べます")
    }

    // ルールのボタンの中の位置（ボタンの左上から。段の座標から ruleLeft, 18 を引いたもの）

    /// 値の 7 セグの窓
    private var valueWindow: some View {
        ZStack {
            RoundedRectangle(cornerRadius: space.length(22)).fill(Color(hex: 0x0E0E0E))
            SevenSegmentText(text: rules.length.clockText, height: isTimed ? 48 : 58, space: space)
        }
        .frame(width: space.length(130), height: space.length(112))
        .position(at(16 + 65, 56 + 56))
    }

    /// 見出しと説明の欄（7 セグの窓と開くボタンの間）
    private static let textLeft: CGFloat = 160
    private static let textWidth: CGFloat = 212

    /// 見出し。開くボタンに重ならないよう、長い「BEAT THE CLOCK」は小さめの文字で欄に収める
    private var headline: some View {
        CenteredText(text: isTimed ? "BEAT THE CLOCK" : "FIRST TO \(rules.targetScore ?? 0)",
                     font: AppFont.teko(size: space.length(isTimed ? 34 : 44), weight: 700), color: .white)
            .lineLimit(1)
            .fixedSize()
            .frame(width: space.length(Self.textWidth), alignment: .leading)
            .clipped()
            .position(at(Self.textLeft + Self.textWidth / 2, 93))
    }

    private var caption: some View {
        Text(shortSummary)
            .font(Font(AppFont.japanese(size: space.length(17)) as CTFont))
            .foregroundStyle(Palette.backgroundText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: space.length(Self.textWidth), alignment: .leading)
            .position(at(Self.textLeft + Self.textWidth / 2, 139))
    }

    /// 開くボタン（パネルは上へ開くので上向きの矢印。開いているあいだは下向き）
    private var chevron: some View {
        ZStack {
            Circle().fill(.white)
                .frame(width: space.length(56), height: space.length(56))
            Image(systemName: "chevron.up")
                .font(.system(size: space.length(26), weight: .heavy))
                .foregroundStyle(.black)
                .rotationEffect(.degrees(isRuleMenuOpen ? 180 : 0))
        }
        .position(at(Self.ruleRight - Self.ruleLeft - 36, 87))
    }

    /// 段に入る短い説明
    private var shortSummary: String {
        guard let target = rules.targetScore else { return "多いほうの勝ち・同点は延長" }
        return rules.deuce ? "2 点差がつくまで" : "先に \(target) 点で勝ち"
    }

    /// 読み上げ用のくわしい説明
    private var summary: String {
        guard let target = rules.targetScore else {
            return "\(rules.length.clockText) で多いほうの勝ち。同点なら次の 1 点で決着"
        }
        return rules.deuce ? "\(target) 点先取。\(target - 1) 対 \(target - 1) からは 2 点差をつけたほうが勝ち"
                           : "先に \(target) 点取ったほうが勝ち"
    }
}

// MARK: - 開いた状態のパネル

struct RuleMenu: View {
    @Binding var length: MatchLength
    @Binding var deuce: Bool
    let space: BoardSpace
    /// 長さを選んだら閉じる
    let onSelect: () -> Void

    static let size = CGSize(width: 820, height: 410)

    private var isTimed: Bool { length.targetScore == nil }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: space.length(40)).fill(.black)
                .shadow(color: .black.opacity(0.7), radius: space.length(15))
            RoundedRectangle(cornerRadius: space.length(30)).fill(Color(hex: 0x262626))
                .padding(space.length(10))

            row(y: 82, title: "POINTS", subtitle: "先取", options: MatchLength.pointCases)
            row(y: 212, title: "TIME", subtitle: "時間制", options: MatchLength.timeCases)

            // 区切りの線は TIME の札（下端 278）の下に間を空けて引く
            Rectangle().fill(.white.opacity(0.08))
                .frame(width: space.length(Self.size.width - 80), height: space.length(2))
                .position(at(Self.size.width / 2, 300))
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
        .position(at(Self.size.width / 2, 350))
    }
}
