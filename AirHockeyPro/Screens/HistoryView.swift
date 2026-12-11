import SwiftUI

/// 対戦履歴画面（Android 版 HistoryActivity + activity_history.xml）
struct HistoryView: View {
    let onBack: () -> Void

    /// 新しい順に表示
    @State private var records: [MatchRecord] = HistoryStore.load().reversed()

    var body: some View {
        BoardScreen(imageName: "history_tate") { space in
            Text("対戦履歴")
                .font(.system(size: space.length(64), weight: .bold))
                .foregroundStyle(.white)
                .position(space.point(400, 95))

            // 八角形の枠の内側にリストを表示
            ScrollView {
                VStack(spacing: space.length(28)) {
                    if records.isEmpty {
                        Text("まだ対戦履歴はありません")
                            .padding(.top, space.length(40))
                    }
                    ForEach(records) { record in
                        Text(record.displayText)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                }
                .font(.system(size: space.length(25), weight: .medium))
                .foregroundStyle(.white)
                .padding(.vertical, space.length(30))
            }
            .scrollIndicators(.hidden)
            .frame(width: space.length(440), height: space.length(840))
            .position(space.point(400, 632))

            Button("戻る", action: onBack)
                .buttonStyle(BlackButtonStyle(fontSize: space.length(28), cornerRadius: space.length(14)))
                .frame(width: space.length(200), height: space.length(70))
                .position(space.point(400, 1170))
        }
    }
}
