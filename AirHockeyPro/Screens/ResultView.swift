import SwiftUI

/// 結果画面（Android 版 ResultActivity + activity_result.xml）
struct ResultView: View {
    let result: MatchResult
    let onBack: () -> Void

    private var player1Won: Bool { result.score1 > result.score2 }

    var body: some View {
        BoardScreen(imageName: player1Won ? "end_aka_ta" : "end_ao_ta") { space in
            // WINNER 枠
            Text(player1Won ? result.player1 : result.player2)
                .font(.system(size: space.length(70), weight: .bold))
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .frame(width: space.length(560))
                .position(space.point(400, 482))

            // SCORE 枠
            Text("\(result.score1)  -  \(result.score2)")
                .font(.system(size: space.length(70), weight: .bold))
                .foregroundStyle(.black)
                .position(space.point(400, 652))

            Button("Back to Menu", action: onBack)
                .buttonStyle(BlackButtonStyle(fontSize: space.length(44), cornerRadius: space.length(16),
                                              fill: .black))
                .frame(width: space.length(420), height: space.length(100))
                .position(space.point(400, 900))
        }
    }
}
