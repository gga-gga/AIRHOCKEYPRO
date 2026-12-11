import SwiftUI

/// 初期画面。
///
/// - 上から題名、2 人対戦 / CPU 対戦の切り替え
/// - 赤い帯が左から、青い帯が右から斜めに差し込み、交わるところに VS。
///   帯は画面の端まであるので名前の欄を広く取れ、長い名前は 2 行に折り返す。
///   赤がプレイヤー1（CPU 対戦では CPU の強さを選ぶ）、青がプレイヤー2
/// - その下にルールのカード（押すとルールを選ぶパネルが開く）
/// - いちばん下に START、右上の丸いボタンで履歴
struct MenuView: View {
    /// (プレイヤー1の名前, プレイヤー2の名前, CPU の強さ（2 人対戦なら nil）, ルール)
    let onStart: (_ player1: String, _ player2: String, _ cpu: CPUDifficulty?, _ rules: MatchRules) -> Void
    let onShowHistory: () -> Void

    @State private var player1Name = ""
    @State private var player2Name = ""
    @State private var isRuleMenuOpen = false
    @FocusState private var focusedField: Field?

    // 前回選んだモード・強さ・ルールを覚えておく
    @AppStorage("isCPUMode") private var isCPUMode = false
    @AppStorage("cpuDifficulty") private var difficultyRaw = CPUDifficulty.normal.rawValue
    @AppStorage("matchLength") private var lengthRaw = MatchLength.points10.rawValue
    @AppStorage("deuce") private var isDeuce = false

    private enum Field { case player1, player2 }

    /// 名前の長さの上限
    private static let maxNameLength = 20

    private var difficulty: Binding<CPUDifficulty> {
        Binding(get: { CPUDifficulty(rawValue: difficultyRaw) ?? .normal },
                set: { difficultyRaw = $0.rawValue })
    }

    private var length: Binding<MatchLength> {
        Binding(get: { MatchLength(rawValue: lengthRaw) ?? .points10 },
                set: { lengthRaw = $0.rawValue })
    }

    private var rules: MatchRules {
        // 時間制ではデュースは使わない
        MatchRules(length: length.wrappedValue, deuce: isDeuce && length.wrappedValue.targetScore != nil)
    }

    // 部品の位置・大きさ（900 x 1300 の座標）
    private let redBand: ClosedRange<CGFloat> = 365...555
    private let blueBand: ClosedRange<CGFloat> = 615...805
    private let fieldSize = CGSize(width: 630, height: 100)
    private let ruleY: CGFloat = 900

    var body: some View {
        ArenaScreen { space in
            // 余白タップでキーボードを閉じる
            Color.clear
                .contentShape(Rectangle())
                .frame(width: space.container.width, height: space.container.height)
                .onTapGesture { focusedField = nil }

            ScreenTitle(text: "AIR HOCKEY PRO", space: space)
                .position(space.point(450, 170))

            CircleIconButton(systemName: "clock.arrow.circlepath", accessibilityLabel: "対戦履歴",
                             space: space) {
                focusedField = nil
                onShowHistory()
            }
            .position(space.point(820, 80))

            SegmentedChoice(options: [false, true],
                            selection: $isCPUMode,
                            label: { $0 ? "CPU対戦" : "2人対戦" },
                            space: space,
                            size: CGSize(width: 420, height: 74),
                            japanese: true,
                            onChange: { focusedField = nil })
                .position(space.point(450, 295))

            redSide(space)
            blueSide(space)
            VersusBadge(space: space)
                .position(space.point(450, (redBand.upperBound + blueBand.lowerBound) / 2))

            RuleCard(rules: rules, isOpen: isRuleMenuOpen, space: space) {
                focusedField = nil
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { isRuleMenuOpen.toggle() }
            }
            .position(space.point(450, ruleY))

            BigCapsuleButton(title: "START", left: Palette.redDark, right: Palette.blueDark, space: space) {
                focusedField = nil
                start()
            }
            .position(space.point(450, 1130))

            if isRuleMenuOpen {
                ruleMenu(space)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isCPUMode)
    }

    // MARK: - プレイヤーの帯

    @ViewBuilder
    private func redSide(_ space: BoardSpace) -> some View {
        SlantedBand(top: redBand.lowerBound, bottom: redBand.upperBound, fromLeft: true,
                    color: Palette.redDark, space: space) {
            BandWatermark(text: "1P", size: 300, space: space)
                .position(space.point(700, 470))
        }
        sideLabel(isCPUMode ? "CPU" : "PLAYER 1", space: space)
            .frame(width: space.length(400), alignment: .leading)
            .position(space.point(80 + 200, 410))
        if isCPUMode {
            // CPU 対戦では名前の欄の代わりに強さを選ぶ
            SegmentedChoice(options: CPUDifficulty.allCases, selection: difficulty,
                            label: { $0.displayName }, space: space,
                            size: CGSize(width: fieldSize.width, height: 80), japanese: true,
                            onChange: { focusedField = nil })
                .position(space.point(395, 482))
                .transition(.opacity)
        } else {
            nameField("Player 1", text: $player1Name, stripe: Palette.redLight, field: .player1, space: space)
                .position(space.point(395, 482))
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private func blueSide(_ space: BoardSpace) -> some View {
        SlantedBand(top: blueBand.lowerBound, bottom: blueBand.upperBound, fromLeft: false,
                    color: Palette.blueDark, space: space) {
            BandWatermark(text: "2P", size: 300, space: space)
                .position(space.point(200, 720))
        }
        sideLabel("PLAYER 2", space: space)
            .frame(width: space.length(400), alignment: .trailing)
            .position(space.point(820 - 200, 660))
        nameField("Player 2", text: $player2Name, stripe: Palette.blueLight, field: .player2, space: space)
            .position(space.point(505, 732))
    }

    private func sideLabel(_ text: String, space: BoardSpace) -> some View {
        CenteredText(text: text, font: AppFont.teko(size: space.length(32), weight: 600), color: .white)
            .fixedSize()
    }

    /// 名前の欄。入力中は 1 行の入力欄、それ以外は 2 行まで折り返して全体を見せる
    private func nameField(_ placeholder: String, text: Binding<String>, stripe: Color,
                           field: Field, space: BoardSpace) -> some View {
        let font = AppFont.teko(size: space.length(52))
        let w = space.length(fieldSize.width), h = space.length(fieldSize.height)
        let faceWidth = PlateBackground.faceWidth(width: w, height: h)
        let isEditing = focusedField == field
        let isEmpty = text.wrappedValue.isEmpty

        return PlateBackground(stripe: stripe)
            .frame(width: w, height: h)
            .overlay(
                TextField(text: text, prompt: Text(placeholder).foregroundStyle(Palette.backgroundText)) {
                    Text(placeholder)
                }
                .font(Font(font as CTFont))
                // 入力中でなければ文字は上に重ねた FittedName で見せる
                .foregroundStyle(isEditing || isEmpty ? Palette.nameText : .clear)
                .tint(Palette.nameText)
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(field == .player1 ? .next : .done)
                .focused($focusedField, equals: field)
                .onSubmit {
                    focusedField = (field == .player1 && !isCPUMode) ? .player2 : nil
                }
                .onChange(of: text.wrappedValue) { _, newValue in
                    if newValue.count > Self.maxNameLength {
                        text.wrappedValue = String(newValue.prefix(Self.maxNameLength))
                    }
                }
                // 大文字の高さの中央を白い面の中央に
                .offset(y: CenteredText.capCenterOffset(font))
                .frame(width: faceWidth)
            )
            .overlay(
                Group {
                    if !isEditing && !isEmpty {
                        FittedName(text: text.wrappedValue, color: Palette.nameText,
                                   fontSize: space.length(52), width: faceWidth, height: h * 0.84)
                            .allowsHitTesting(false)
                    }
                }
            )
    }

    // MARK: - ルール

    private func ruleMenu(_ space: BoardSpace) -> some View {
        ZStack(alignment: .topLeading) {
            // パネルの外を押すと閉じる
            Color.black.opacity(0.35)
                .frame(width: space.container.width, height: space.container.height)
                .contentShape(Rectangle())
                .onTapGesture { closeRuleMenu() }

            RuleMenu(length: length, deuce: $isDeuce, space: space, onSelect: closeRuleMenu)
                // カードに重ねて、下へ開く
                .position(space.point(450, ruleY - 85 + RuleMenu.size.height / 2))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
    }

    private func closeRuleMenu() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { isRuleMenuOpen = false }
    }

    private func start() {
        let player2 = normalized(player2Name, fallback: "Player 2")
        if isCPUMode {
            let level = difficulty.wrappedValue
            onStart("CPU（\(level.displayName)）", player2, level, rules)
        } else {
            onStart(normalized(player1Name, fallback: "Player 1"), player2, nil, rules)
        }
    }

    private func normalized(_ name: String, fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
