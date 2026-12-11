import SwiftUI

/// 対戦画面（Android 版 GameActivity + ポーズダイアログ）。
/// 背景・台は GameTableView がコードで描き、その上にマレットとパック（GameView）、
/// さらに得点・名前・中断ボタンを重ねる。
/// iPad を机に置いて向かい合って遊ぶ前提で、プレイヤー1（赤・上）の名前は上下反転。
struct GameScreen: View {
    let player1: String
    let player2: String
    /// CPU 対戦のときの CPU の強さ（上側・赤が CPU）。nil なら 2 人対戦
    let cpu: CPUDifficulty?
    let onFinish: (MatchResult) -> Void
    let onExit: () -> Void

    @StateObject private var controller: GameController

    init(player1: String, player2: String, cpu: CPUDifficulty?,
         onFinish: @escaping (MatchResult) -> Void, onExit: @escaping () -> Void) {
        self.player1 = player1
        self.player2 = player2
        self.cpu = cpu
        self.onFinish = onFinish
        self.onExit = onExit
        _controller = StateObject(wrappedValue: GameController(cpu: cpu))
    }

    /// CPU 対戦では人は下側の 1 人だけなので、上側の表示も下から読める向きにする
    private var isCPUMatch: Bool { cpu != nil }
    @Environment(\.scenePhase) private var scenePhase

    // 左側の操作列（中断ボタン・得点・中断ボタン）の位置（盤面座標）
    private let sideColumnX: CGFloat = 64.5
    private let pauseButtonOffset: CGFloat = 288

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: Board.size)
            let midY = Board.center.y

            ZStack(alignment: .topLeading) {
                GameTableView()
                    .frame(width: geo.size.width, height: geo.size.height)

                GameViewRepresentable(controller: controller)
                    .frame(width: geo.size.width, height: geo.size.height)

                // 名前（プレートの白い面）
                PlayerNameLabel(name: player1, space: space)
                    .rotationEffect(.degrees(isCPUMatch ? 0 : 180))
                    .position(space.point(Board.center.x, 182.5))
                PlayerNameLabel(name: player2, space: space)
                    .position(space.point(Board.center.x, 2 * midY - 182.5))

                // 得点
                ScoreBoard(score1: controller.score1, score2: controller.score2, space: space)
                    .position(space.point(sideColumnX, midY))

                // 中断ボタン（得点の上下）。CPU 対戦では CPU 側（上）のボタンは出さない
                if !isCPUMatch {
                    PauseCircleButton(space: space) { controller.pause() }
                        .position(space.point(sideColumnX, midY - pauseButtonOffset))
                        .disabled(controller.isPaused)
                }
                PauseCircleButton(space: space) { controller.pause() }
                    .position(space.point(sideColumnX, midY + pauseButtonOffset))
                    .disabled(controller.isPaused)

                if controller.isPaused {
                    Color.black.opacity(0.45)
                        .frame(width: geo.size.width, height: geo.size.height)
                    PauseMenu(space: space,
                              onResume: { controller.resume() },
                              onExit: onExit)
                        // 2 人対戦では両プレイヤーから読めるよう横向き。CPU 対戦では人の向き
                        .rotationEffect(.degrees(isCPUMatch ? 0 : 90))
                        .position(space.containerCenter)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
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
}

private struct PauseMenu: View {
    let space: BoardSpace
    let onResume: () -> Void
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: space.length(20)) {
            Text("MENU")
                .font(.system(size: space.length(50), weight: .bold).width(.condensed))
                .foregroundStyle(.white)

            Button("Resume", action: onResume)
                .buttonStyle(BlackButtonStyle(fontSize: space.length(28),
                                              cornerRadius: space.length(12),
                                              fill: Palette.blueDark))
                .frame(width: space.length(220), height: space.length(64))

            Button("Exit", action: onExit)
                .buttonStyle(BlackButtonStyle(fontSize: space.length(28),
                                              cornerRadius: space.length(12),
                                              fill: Palette.redDark))
                .frame(width: space.length(220), height: space.length(64))
        }
        .padding(space.length(30))
        .frame(width: space.length(320), height: space.length(330))
        .background(
            RoundedRectangle(cornerRadius: space.length(40))
                .fill(Palette.frame)
                .overlay(RoundedRectangle(cornerRadius: space.length(40))
                    .stroke(.black, lineWidth: space.length(9)))
        )
    }
}
