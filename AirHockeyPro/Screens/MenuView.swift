import SwiftUI

/// タイトル画面（Android 版 MainActivity + activity_main.xml）
struct MenuView: View {
    let onStart: (_ player1: String, _ player2: String) -> Void
    let onShowHistory: () -> Void

    @State private var player1Name = ""
    @State private var player2Name = ""
    @FocusState private var focusedField: Field?

    private enum Field { case player1, player2 }

    var body: some View {
        BoardScreen(imageName: "start_tate") { space in
            // 余白タップでキーボードを閉じる
            Color.clear
                .contentShape(Rectangle())
                .frame(width: space.container.width, height: space.container.height)
                .onTapGesture { focusedField = nil }

            Text("Your Name")
                .font(.system(size: space.length(30), weight: .black))
                .foregroundStyle(Color.buttonBlack)
                .position(space.point(400, 420))

            nameField("Player 1", text: $player1Name, color: .player1Field, field: .player1, space: space)
                .position(space.point(400, 510))

            nameField("Player 2", text: $player2Name, color: .player2Field, field: .player2, space: space)
                .position(space.point(400, 640))

            Button("対戦開始") {
                focusedField = nil
                onStart(normalized(player1Name, fallback: "Player 1"),
                        normalized(player2Name, fallback: "Player 2"))
            }
            .buttonStyle(BlackButtonStyle(fontSize: space.length(30), cornerRadius: space.length(16)))
            .frame(width: space.length(300), height: space.length(100))
            .position(space.point(400, 800))

            Button("履歴") {
                focusedField = nil
                onShowHistory()
            }
            .buttonStyle(BlackButtonStyle(fontSize: space.length(30), cornerRadius: space.length(16)))
            .frame(width: space.length(160), height: space.length(80))
            .position(space.point(400, 920))
        }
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
            focusedField = (field == .player1) ? .player2 : nil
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
