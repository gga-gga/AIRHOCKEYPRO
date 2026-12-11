import SwiftUI

/// タイトル画面（Android 版 MainActivity + activity_main.xml）
struct MenuView: View {
    /// (プレイヤー1の名前, プレイヤー2の名前, CPU の強さ（2 人対戦なら nil）, ルール)
    let onStart: (_ player1: String, _ player2: String, _ cpu: CPUDifficulty?, _ rules: MatchRules) -> Void
    let onShowHistory: () -> Void

    @State private var player1Name = ""
    @State private var player2Name = ""
    @FocusState private var focusedField: Field?

    // 前回選んだモードと強さを覚えておく
    @AppStorage("isCPUMode") private var isCPUMode = false
    @AppStorage("cpuDifficulty") private var difficultyRaw = CPUDifficulty.normal.rawValue
    // 前回選んだルールも覚えておく
    @AppStorage("matchLength") private var lengthRaw = MatchLength.points10.rawValue
    @AppStorage("deuce") private var isDeuce = false

    private enum Field { case player1, player2 }

    private var difficulty: CPUDifficulty {
        CPUDifficulty(rawValue: difficultyRaw) ?? .normal
    }

    private var length: MatchLength {
        MatchLength(rawValue: lengthRaw) ?? .points10
    }

    private var rules: MatchRules {
        MatchRules(length: length, deuce: isDeuce)
    }

    // 1 行の高さ（背景画像の座標 800 x 1280）
    private let choiceHeight: CGFloat = 54
    private let fieldHeight: CGFloat = 80

    var body: some View {
        BoardScreen(imageName: "start_tate") { space in
            // 余白タップでキーボードを閉じる
            Color.clear
                .contentShape(Rectangle())
                .frame(width: space.container.width, height: space.container.height)
                .onTapGesture { focusedField = nil }

            // 背景の白い部分（y = 300〜1010）に縦に並べる。
            // CPU 対戦の強さなど、出たり消えたりする行があっても全体が中央にそろう
            VStack(spacing: space.length(14)) {
                // 2 人対戦 / CPU 対戦
                HStack(spacing: space.length(12)) {
                    choiceButton("2人対戦", selected: !isCPUMode, space: space) { isCPUMode = false }
                    choiceButton("CPU対戦", selected: isCPUMode, space: space) { isCPUMode = true }
                }
                .frame(width: space.length(412), height: space.length(choiceHeight + 6))

                sectionLabel("Your Name", space: space)

                // 上側（赤）：CPU 対戦では CPU
                if isCPUMode {
                    Text("CPU")
                        .font(.system(size: space.length(30), weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: space.length(400), height: space.length(fieldHeight))
                        .background(Color.player1Field.opacity(0.75))
                } else {
                    nameField("Player 1", text: $player1Name, color: .player1Field, field: .player1, space: space)
                }

                nameField("Player 2", text: $player2Name, color: .player2Field, field: .player2, space: space)

                if isCPUMode {
                    HStack(spacing: space.length(10)) {
                        ForEach(CPUDifficulty.allCases) { level in
                            choiceButton(level.displayName, selected: level == difficulty, space: space) {
                                difficultyRaw = level.rawValue
                            }
                        }
                    }
                    .frame(width: space.length(420), height: space.length(choiceHeight))
                }

                sectionLabel("ルール", space: space)

                // 何点先取か、2 分間の時間制か
                HStack(spacing: space.length(10)) {
                    ForEach(MatchLength.allCases) { option in
                        choiceButton(option.displayName, selected: option == length, space: space) {
                            lengthRaw = option.rawValue
                        }
                    }
                }
                .frame(width: space.length(460), height: space.length(choiceHeight))

                // デュース（先取点の試合だけ）。時間制では同点のときの決め方を説明する
                Group {
                    if let target = length.targetScore {
                        HStack(spacing: space.length(10)) {
                            choiceButton("デュースなし", selected: !isDeuce, space: space) { isDeuce = false }
                            choiceButton("デュースあり", selected: isDeuce, space: space) { isDeuce = true }
                        }
                        .frame(width: space.length(460), height: space.length(choiceHeight))
                        .overlay(alignment: .bottom) {
                            Text(isDeuce ? "\(target - 1) 対 \(target - 1) からは 2 点差がつくまで続けます"
                                         : "先に \(target) 点取ったほうの勝ち")
                                .font(.system(size: space.length(17), weight: .bold))
                                .foregroundStyle(Color.buttonBlack.opacity(0.7))
                                .fixedSize()
                                .offset(y: space.length(24))
                        }
                    } else {
                        Text("2 分たって同点なら、延長戦で次の 1 点を取ったほうの勝ち")
                            .font(.system(size: space.length(19), weight: .bold))
                            .foregroundStyle(Color.buttonBlack.opacity(0.7))
                            .frame(height: space.length(choiceHeight))
                    }
                }
                .padding(.bottom, space.length(16))

                HStack(spacing: space.length(20)) {
                    Button("対戦開始") {
                        focusedField = nil
                        start()
                    }
                    .buttonStyle(BlackButtonStyle(fontSize: space.length(30), cornerRadius: space.length(16)))
                    .frame(width: space.length(280), height: space.length(90))

                    Button("履歴") {
                        focusedField = nil
                        onShowHistory()
                    }
                    .buttonStyle(BlackButtonStyle(fontSize: space.length(30), cornerRadius: space.length(16)))
                    .frame(width: space.length(140), height: space.length(90))
                }
            }
            .position(space.point(400, 660))
        }
    }

    private func sectionLabel(_ title: String, space: BoardSpace) -> some View {
        Text(title)
            .font(.system(size: space.length(28), weight: .black))
            .foregroundStyle(Color.buttonBlack)
    }

    private func start() {
        let player2 = normalized(player2Name, fallback: "Player 2")
        if isCPUMode {
            onStart("CPU（\(difficulty.displayName)）", player2, difficulty, rules)
        } else {
            onStart(normalized(player1Name, fallback: "Player 1"), player2, nil, rules)
        }
    }

    /// 選択肢のボタン（選ばれているものは黒地、それ以外は白地）
    private func choiceButton(_ title: String, selected: Bool, space: BoardSpace,
                              action: @escaping () -> Void) -> some View {
        Button {
            focusedField = nil
            action()
        } label: {
            Text(title)
                .font(.system(size: space.length(24), weight: .black))
                .foregroundStyle(selected ? .white : Color.buttonBlack)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: space.length(12))
                        .fill(selected ? Color.buttonBlack : .white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: space.length(12))
                        .stroke(Color.buttonBlack, lineWidth: space.length(3))
                )
        }
        .buttonStyle(.plain)
    }

    private func nameField(_ placeholder: String,
                           text: Binding<String>,
                           color: Color,
                           field: Field,
                           space: BoardSpace) -> some View {
        TextField(text: text, prompt: Text(placeholder).foregroundStyle(.white.opacity(0.85))) {
            Text(placeholder)
        }
        .font(.system(size: space.length(30), weight: .black))
        .foregroundStyle(.white)
        .tint(.white)
        .multilineTextAlignment(.center)
        .textInputAutocapitalization(.words)
        .autocorrectionDisabled()
        .submitLabel(field == .player1 ? .next : .done)
        .focused($focusedField, equals: field)
        .onSubmit {
            focusedField = (field == .player1 && !isCPUMode) ? .player2 : nil
        }
        .padding(.horizontal, space.length(10))
        .frame(width: space.length(400), height: space.length(fieldHeight))
        .background(color)
    }

    private func normalized(_ name: String, fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
