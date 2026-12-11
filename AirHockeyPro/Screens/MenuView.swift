import SwiftUI

/// タイトル画面（Android 版 MainActivity + activity_main.xml）
struct MenuView: View {
    /// (プレイヤー1の名前, プレイヤー2の名前, CPU の強さ。2 人対戦なら nil)
    let onStart: (_ player1: String, _ player2: String, _ cpu: CPUDifficulty?) -> Void
    let onShowHistory: () -> Void

    @State private var player1Name = ""
    @State private var player2Name = ""
    @FocusState private var focusedField: Field?

    // 前回選んだモードと強さを覚えておく
    @AppStorage("isCPUMode") private var isCPUMode = false
    @AppStorage("cpuDifficulty") private var difficultyRaw = CPUDifficulty.normal.rawValue

    private enum Field { case player1, player2 }

    private var difficulty: CPUDifficulty {
        CPUDifficulty(rawValue: difficultyRaw) ?? .normal
    }

    var body: some View {
        BoardScreen(imageName: "start_tate") { space in
            // 余白タップでキーボードを閉じる
            Color.clear
                .contentShape(Rectangle())
                .frame(width: space.container.width, height: space.container.height)
                .onTapGesture { focusedField = nil }

            // 2 人対戦 / CPU 対戦
            HStack(spacing: space.length(12)) {
                choiceButton("2人対戦", selected: !isCPUMode, space: space) { isCPUMode = false }
                choiceButton("CPU対戦", selected: isCPUMode, space: space) { isCPUMode = true }
            }
            .frame(width: space.length(412), height: space.length(64))
            .position(space.point(400, 365))

            Text("Your Name")
                .font(.system(size: space.length(30), weight: .black))
                .foregroundStyle(Color.buttonBlack)
                .position(space.point(400, 445))

            // 上側（赤）：CPU 対戦では CPU
            Group {
                if isCPUMode {
                    Text("CPU")
                        .font(.system(size: space.length(30), weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: space.length(400), height: space.length(100))
                        .background(Color.player1Field.opacity(0.75))
                } else {
                    nameField("Player 1", text: $player1Name, color: .player1Field, field: .player1, space: space)
                }
            }
            .position(space.point(400, 525))

            nameField("Player 2", text: $player2Name, color: .player2Field, field: .player2, space: space)
                .position(space.point(400, 645))

            if isCPUMode {
                HStack(spacing: space.length(10)) {
                    ForEach(CPUDifficulty.allCases) { level in
                        choiceButton(level.displayName, selected: level == difficulty, space: space) {
                            difficultyRaw = level.rawValue
                        }
                    }
                }
                .frame(width: space.length(420), height: space.length(60))
                .position(space.point(400, 745))
            }

            Button("対戦開始") {
                focusedField = nil
                start()
            }
            .buttonStyle(BlackButtonStyle(fontSize: space.length(30), cornerRadius: space.length(16)))
            .frame(width: space.length(300), height: space.length(100))
            .position(space.point(400, 850))

            Button("履歴") {
                focusedField = nil
                onShowHistory()
            }
            .buttonStyle(BlackButtonStyle(fontSize: space.length(30), cornerRadius: space.length(16)))
            .frame(width: space.length(160), height: space.length(80))
            .position(space.point(400, 960))
        }
    }

    private func start() {
        let player2 = normalized(player2Name, fallback: "Player 2")
        if isCPUMode {
            onStart("CPU（\(difficulty.displayName)）", player2, difficulty)
        } else {
            onStart(normalized(player1Name, fallback: "Player 1"), player2, nil)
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
        .frame(width: space.length(400), height: space.length(100))
        .background(color)
    }

    private func normalized(_ name: String, fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
