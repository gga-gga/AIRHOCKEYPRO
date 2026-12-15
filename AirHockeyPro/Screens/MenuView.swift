import SwiftUI

/// 初期画面（HOME）。
///
/// - 上から題名、右上の丸いボタンで履歴、左上の丸いボタンで遊び方（チュートリアル）。
///   はじめて HOME に来たときだけ、遊び方の案内を 1 回出す
/// - 赤い帯が左から、青い帯が右から斜めに差し込み、交わるところに VS（対戦カード画面と同じ並び）。
///   帯は画面の端まであるので名前の欄を広く取れ、長い名前は 2 行に折り返す。
///   赤がプレイヤー1（CPU 対戦では CPU の強さを選ぶ）、青がプレイヤー2。
///   名前の欄を上に置くので、入力中もキーボードに隠れない
/// - その下に設定の段：左で 2 人対戦 / CPU 対戦、右でルール（押すとパネルが上向きに開く。
///   ルールを選んでも開いたままで、ルールの側をもう一度押すか、パネルの外を押すと閉じる）
/// - いちばん下に START
struct MenuView: View {
    /// (プレイヤー1の名前, プレイヤー2の名前, CPU の強さ（2 人対戦なら nil）, ルール)
    let onStart: (_ player1: String, _ player2: String, _ cpu: CPUDifficulty?, _ rules: MatchRules) -> Void
    let onShowHistory: () -> Void
    let onShowTutorial: () -> Void

    @State private var player1Name = ""
    @State private var player2Name = ""
    @State private var isRuleMenuOpen = false
    /// 遊び方の案内を出しているか（はじめて HOME に来たとき、または ？ を押したとき）
    @State private var showsTutorialOffer = false
    /// 案内が、はじめての人へのもの（WELCOME）か。false なら ？ から開いたもの
    @State private var tutorialOfferIsWelcome = true
    @AppStorage(TutorialStore.offeredKey) private var tutorialOffered = false
    /// モードを切り替えた時刻。変わった赤い帯に光を走らせる
    @State private var modeChangedAt = Date.distantPast
    /// 名前を最後に打った時刻。打っている間は入力位置の棒を点けたままにする
    @State private var nameEditedAt = Date.distantPast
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
    private let redBand: ClosedRange<CGFloat> = 280...470
    private let blueBand: ClosedRange<CGFloat> = 530...720
    private let fieldSize = CGSize(width: 630, height: 100)
    /// 設定の段の中央
    private let settingsY: CGFloat = 895
    private var settingsTop: CGFloat { settingsY - SettingsPanel.size.height / 2 }

    var body: some View {
        ArenaScreen { space in
            // 余白タップでキーボードを閉じる
            Color.clear
                .contentShape(Rectangle())
                .frame(width: space.container.width, height: space.container.height)
                .onTapGesture { focusedField = nil }

            ScreenTitle(text: "HOME", space: space)
                .position(space.point(450, 170))

            CircleIconButton(systemName: "clock.arrow.circlepath", accessibilityLabel: "対戦履歴",
                             space: space) {
                focusedField = nil
                onShowHistory()
            }
            .position(space.point(820, 80))

            CircleIconButton(systemName: "questionmark", accessibilityLabel: "遊び方", space: space) {
                focusedField = nil
                // いきなり遊び方へ進まず、まず何が始まるかを見せて選んでもらう
                tutorialOfferIsWelcome = false
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showsTutorialOffer = true }
            }
            .position(space.point(80, 80))

            redSide(space)
            blueSide(space)
            VersusBadge(space: space)
                .position(space.point(450, (redBand.upperBound + blueBand.lowerBound) / 2))

            SettingsPanel(isCPUMode: $isCPUMode, rules: rules, isRuleMenuOpen: isRuleMenuOpen, space: space,
                          onModeChange: { focusedField = nil }) {
                focusedField = nil
                if isRuleMenuOpen {
                    closeRuleMenu()
                } else {
                    SoundPlayer.shared.play(.panelOpen)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { isRuleMenuOpen = true }
                }
            }
            .position(space.point(450, settingsY))

            BigCapsuleButton(title: "START", left: Palette.redDark, right: Palette.blueDark, space: space) {
                focusedField = nil
                start()
            }
            .position(space.point(450, 1130))

            if isRuleMenuOpen {
                ruleMenu(space)
            }
            if showsTutorialOffer {
                tutorialOffer(space)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isCPUMode)
        .onChange(of: isCPUMode) { _, _ in modeChangedAt = .now }
        .onAppear {
            BGMPlayer.shared.play(.menu)   // 履歴から戻ったときは同じ曲が続く
            // はじめて HOME に来たら、帯が抜けて HOME が見えてから遊び方を案内する（1 回だけ）
            if !tutorialOffered {
                tutorialOffered = true
                tutorialOfferIsWelcome = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showsTutorialOffer = true }
                }
            }
        }
    }

    // MARK: - プレイヤーの帯

    @ViewBuilder
    private func redSide(_ space: BoardSpace) -> some View {
        SlantedBand(top: redBand.lowerBound, bottom: redBand.upperBound, fromLeft: true,
                    color: Palette.redDark, space: space) {
            BandWatermark(text: isCPUMode ? "CPU" : "1P", size: 300, space: space)
                .position(space.point(700, 385))
            // 下の設定の段でモードを切り替えたら、中身が変わったこの帯に光が走る
            BandSweep(startedAt: modeChangedAt, top: redBand.lowerBound, bottom: redBand.upperBound, space: space)
        }
        sideLabel(isCPUMode ? "CPU" : "1P", space: space)
            .frame(width: space.length(400), alignment: .leading)
            .position(space.point(80 + 200, 325))
        if isCPUMode {
            // CPU 対戦では名前の欄の代わりに強さを選ぶ
            SegmentedChoice(options: CPUDifficulty.allCases, selection: difficulty,
                            label: { $0.displayName }, space: space,
                            size: CGSize(width: fieldSize.width, height: 80), japanese: true,
                            onChange: { focusedField = nil })
                .position(space.point(395, 395))
                .transition(.opacity)
        } else {
            nameField("Player 1", text: $player1Name, stripe: Palette.redLight, field: .player1, space: space)
                .position(space.point(395, 397))
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private func blueSide(_ space: BoardSpace) -> some View {
        SlantedBand(top: blueBand.lowerBound, bottom: blueBand.upperBound, fromLeft: false,
                    color: Palette.blueDark, space: space) {
            BandWatermark(text: "2P", size: 300, space: space)
                .position(space.point(200, 635))
        }
        sideLabel("2P", space: space)
            .frame(width: space.length(400), alignment: .trailing)
            .position(space.point(820 - 200, 575))
        nameField("Player 2", text: $player2Name, stripe: Palette.blueLight, field: .player2, space: space)
            .position(space.point(505, 647))
    }

    private func sideLabel(_ text: String, space: BoardSpace) -> some View {
        CenteredText(text: text, font: AppFont.teko(size: space.length(32), weight: 600), color: .white)
            .fixedSize()
    }

    /// 名前の欄。入力中は 1 行の入力欄、それ以外は 2 行まで折り返して全体を見せる
    private func nameField(_ placeholder: String, text: Binding<String>, stripe: Color,
                           field: Field, space: BoardSpace) -> some View {
        let font = AppFont.teko(size: space.length(60))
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
                // ふつうの入力位置の棒は細く、Teko の行の高さで文字の上下にはみ出すので隠し、上に NameCaret を重ねる
                .tint(.clear)
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(field == .player1 ? .next : .done)
                .focused($focusedField, equals: field)
                .onSubmit {
                    focusedField = (field == .player1 && !isCPUMode) ? .player2 : nil
                }
                .onChange(of: text.wrappedValue) { _, newValue in
                    nameEditedAt = .now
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
                    if isEditing {
                        NameCaret(text: text.wrappedValue, placeholder: placeholder, font: font, color: stripe,
                                  limit: faceWidth / 2, editedAt: nameEditedAt)
                    }
                }
            )
            .overlay(
                Group {
                    if !isEditing && !isEmpty {
                        FittedName(text: text.wrappedValue, color: Palette.nameText,
                                   fontSize: space.length(60), width: faceWidth, height: h * 0.84)
                            .allowsHitTesting(false)
                    }
                }
            )
    }

    // MARK: - ルール

    /// 暗い幕とパネルを別々に出し入れする（幕はふわっと、パネルは段から上へせり出す）
    @ViewBuilder
    private func ruleMenu(_ space: BoardSpace) -> some View {
            // パネルの外を押すと閉じる。設定の段は暗くせず、どこから開いたか見えるようにする
            // （段は押せるまま：モードはそのまま切り替えられ、ルールの側を押すと閉じる）
            let cutout = DimCutout(hole: CGRect(origin: space.point(450 - SettingsPanel.size.width / 2, settingsTop),
                                                size: CGSize(width: space.length(SettingsPanel.size.width),
                                                             height: space.length(SettingsPanel.size.height))),
                                   cornerRadius: space.length(40))
            cutout
                .fill(.black.opacity(Self.dimOpacity), style: FillStyle(eoFill: true))
                .frame(width: space.container.width, height: space.container.height)
                .contentShape(cutout, eoFill: true)
                .onTapGesture { closeRuleMenu() }
                .transition(.opacity)

            RuleMenu(length: length, deuce: $isDeuce, space: space)
                // 設定の段のすぐ上に、上へ開く
                .position(space.point(450, settingsTop - Self.menuGap - RuleMenu.size.height / 2))
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom))
                    .combined(with: .offset(y: space.length(14))))
    }

    /// ルールのパネルと設定の段のすき間
    private static let menuGap: CGFloat = 20
    /// パネルを開いたとき、設定の段とパネル以外にかける幕の濃さ
    private static let dimOpacity: Double = 0.65

    private func closeRuleMenu() {
        guard isRuleMenuOpen else { return }
        SoundPlayer.shared.play(.panelClose)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { isRuleMenuOpen = false }
    }

    // MARK: - はじめての人への案内

    @ViewBuilder
    private func tutorialOffer(_ space: BoardSpace) -> some View {
        Color.black.opacity(0.65)
            .frame(width: space.container.width, height: space.container.height)
            .contentShape(Rectangle())
            .onTapGesture { closeTutorialOffer() }
            .transition(.opacity)
        TutorialOfferCard(space: space, isWelcome: tutorialOfferIsWelcome, onWatch: {
            closeTutorialOffer()
            onShowTutorial()
        }, onLater: { closeTutorialOffer() })
            .position(space.point(450, 650))
            .transition(.opacity.combined(with: .scale(scale: 0.94)))
    }

    private func closeTutorialOffer() {
        withAnimation(.easeOut(duration: 0.2)) { showsTutorialOffer = false }
    }

    private func start() {
        BGMPlayer.shared.stop(fade: 0.3)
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

/// はじめての人への案内の札：遊び方を見るか、あとにするか
/// 名前の欄の入力位置の棒。ふつうの細い棒の代わりに、欄のストライプと同じ色の太い丸い棒を、
/// 大文字と同じ高さで文字の後ろ（空なら「Player 1」の前）に出す。パチパチ点滅させず、ゆっくり明るさが息づく。
/// 打っている間（最後に打ってから 0.5 秒）は点けたまま。棒はいつも文字の後ろに出す（名前は後ろへ打ち足していくもの）
private struct NameCaret: View {
    let text: String
    let placeholder: String
    let font: UIFont
    let color: Color
    /// 欄の中央から左右へ出してよい距離
    let limit: CGFloat
    let editedAt: Date

    var body: some View {
        let isEmpty = text.isEmpty
        let textWidth = ((isEmpty ? placeholder : text) as NSString).size(withAttributes: [.font: font]).width
        let thickness = max(3, font.pointSize * 0.075)
        let gap = font.pointSize * 0.07
        let reach = textWidth / 2 + gap + thickness / 2
        let x = min(max(isEmpty ? -reach : reach, -limit), limit)
        TimelineView(.animation) { context in
            let since = context.date.timeIntervalSince(editedAt)
            let breath = since < 0.5 ? 1 : 0.5 + 0.5 * cos((since - 0.5) * 2 * Double.pi / 1.1)
            Capsule()
                .fill(color)
                .frame(width: thickness, height: font.capHeight * 1.08)
                .shadow(color: color.opacity(0.6 * breath), radius: thickness * 0.9)
                .opacity(0.15 + 0.85 * breath)
                .offset(x: x)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 遊び方の案内。はじめて HOME に来たとき（WELCOME）と、？ を押したとき（HOW TO PLAY。始める前にひと呼吸置く）で文言を変える
private struct TutorialOfferCard: View {
    let space: BoardSpace
    var isWelcome = true
    let onWatch: () -> Void
    let onLater: () -> Void

    var body: some View {
        VStack(spacing: space.length(22)) {
            CenteredText(text: isWelcome ? "WELCOME!" : "HOW TO PLAY",
                         font: AppFont.teko(size: space.length(92), weight: 700), color: .white)
                .fixedSize()
            text(isWelcome ? "まずは練習してみよう！" : "遊び方を練習しよう", size: 34, color: .white)
            text(isWelcome ? "本物の台で、動かす・打つ・守るを\nひとつずつ体験できます"
                           : "本物の台で、動かす・打つ・守る・ルールを\n6 つのステップで体験できます",
                 size: 22, color: Color(hex: 0xB5B5B5))
                .frame(width: space.length(620))
            BigCapsuleButton(title: isWelcome ? "HOW TO PLAY" : "START", left: Palette.redDark, right: Palette.blueDark,
                             space: space, action: onWatch)
                .padding(.top, space.length(6))
            Button(action: onLater) {
                text(isWelcome ? "あとで" : "もどる", size: 24, color: .white)
                    .frame(width: space.length(200), height: space.length(56))
                    .background(Capsule().fill(Color(hex: 0x4A4A4A)))
            }
            .buttonStyle(PressScaleButtonStyle())
        }
        .padding(.vertical, space.length(40))
        .frame(width: space.length(760))
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: space.length(44)).fill(.black)
                    .shadow(color: .black.opacity(0.7), radius: space.length(18))
                RoundedRectangle(cornerRadius: space.length(34)).fill(Color(hex: 0x262626))
                    .padding(space.length(10))
            }
        )
    }

    private func text(_ string: String, size: CGFloat, color: Color) -> some View {
        Text(string)
            .font(Font(AppFont.japanese(size: space.length(size)) as CTFont))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 全面を塗り、hole の角丸の四角だけ抜く（even-odd で塗る）
private struct DimCutout: Shape {
    let hole: CGRect
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRoundedRect(in: hole, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        return path
    }
}

/// 帯を横切る光の筋（0.5 秒）。startedAt から走り、終わったら何も描かない
private struct BandSweep: View {
    let startedAt: Date
    let top: CGFloat
    let bottom: CGFloat
    let space: BoardSpace

    private static let duration = 0.5

    /// 走り終わったら描き直して TimelineView を止める
    @State private var finished = false

    var body: some View {
        let _ = finished
        let running = Date.now.timeIntervalSince(startedAt) < Self.duration
        TimelineView(.animation(paused: !running)) { context in
            let k = context.date.timeIntervalSince(startedAt) / Self.duration
            if k >= 0 && k < 1 {
                let eased = 1 - pow(1 - k, 3)
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.35 * (1 - k)), .white.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: space.length(320), height: space.length(bottom - top + 20))
                    .position(space.point(-200 + 1300 * eased, (top + bottom) / 2))
            }
        }
        .allowsHitTesting(false)
        .onChange(of: startedAt) { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration + 0.05) { finished.toggle() }
        }
    }
}
