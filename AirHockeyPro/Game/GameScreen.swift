import SwiftUI

/// 対戦画面（Android 版 GameActivity + activity_game.xml + custom_pause_dialog.xml）。
/// iPad を机に置いて向かい合って遊ぶ前提で、プレイヤー1（赤・上）側の表示は上下反転。
struct GameScreen: View {
    let player1: String
    let player2: String
    let onFinish: (MatchResult) -> Void
    let onExit: () -> Void

    @StateObject private var controller = GameController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        BoardScreen(imageName: "air_hockey3") { space in
            GameViewRepresentable(controller: controller)
                .frame(width: space.container.width, height: space.container.height)

            // プレイヤー1（上・赤）：スコアは六角形、名前は平行四辺形の中
            scoreText(controller.score1, space)
                .rotationEffect(.degrees(180))
                .position(space.point(195, 100))
            nameText(player1, space)
                .rotationEffect(.degrees(180))
                .position(space.point(408, 58))

            // プレイヤー2（下・青）
            scoreText(controller.score2, space)
                .position(space.point(608, 1180))
            nameText(player2, space)
                .position(space.point(398, 1212))

            // ポーズボタン（それぞれの手元側）
            pauseButton(space)
                .rotationEffect(.degrees(180))
                .position(space.point(690, 105))
            pauseButton(space)
                .position(space.point(110, 1175))

            if controller.isPaused {
                Color.black.opacity(0.45)
                    .frame(width: space.container.width, height: space.container.height)
                PauseMenu(space: space,
                          onResume: { controller.resume() },
                          onExit: onExit)
                    .rotationEffect(.degrees(90)) // 両プレイヤーから読めるよう横向き
                    .position(space.containerCenter)
            }
        }
        .defersSystemGestures(on: .all)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            controller.onFinish = { s1, s2 in
                onFinish(MatchResult(player1: player1, player2: player2, score1: s1, score2: s2))
            }
            controller.start()
        }
        .onChange(of: scenePhase) { _, phase in
            // ホームに戻ったり通知センターを開いたりしたら一時停止
            if phase != .active {
                controller.pause()
            }
        }
    }

    private func scoreText(_ score: Int, _ space: BoardSpace) -> some View {
        Text("\(score)")
            .font(.custom(AppFont.rakkas, size: space.length(80)))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.4), radius: 2, x: 1, y: 1)
            .allowsHitTesting(false)
    }

    private func nameText(_ name: String, _ space: BoardSpace) -> some View {
        Text(name)
            .font(.custom(AppFont.rakkas, size: space.length(38)))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(width: space.length(250))
            .shadow(color: .black.opacity(0.4), radius: 2, x: 1, y: 1)
            .allowsHitTesting(false)
    }

    private func pauseButton(_ space: BoardSpace) -> some View {
        Button {
            controller.pause()
        } label: {
            Text("||")
        }
        .buttonStyle(BlackButtonStyle(fontSize: space.length(40), cornerRadius: space.length(45)))
        .frame(width: space.length(90), height: space.length(90))
        .disabled(controller.isPaused)
    }
}

private struct PauseMenu: View {
    let space: BoardSpace
    let onResume: () -> Void
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: space.length(20)) {
            Text("MENU")
                .font(.system(size: space.length(50), weight: .bold))
                .foregroundStyle(.white)

            Button("Resume", action: onResume)
                .buttonStyle(BlackButtonStyle(fontSize: space.length(28),
                                              cornerRadius: space.length(12),
                                              fill: .resumeGreen))
                .frame(width: space.length(200), height: space.length(64))

            Button("Exit", action: onExit)
                .buttonStyle(BlackButtonStyle(fontSize: space.length(28),
                                              cornerRadius: space.length(12),
                                              fill: .exitRed))
                .frame(width: space.length(200), height: space.length(64))
        }
        .padding(space.length(30))
        .frame(width: space.length(300), height: space.length(320))
        .background(RoundedRectangle(cornerRadius: space.length(50)).fill(Color.buttonBlack))
    }
}
