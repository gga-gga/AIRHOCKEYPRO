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
    let rules: MatchRules
    let onFinish: (MatchResult) -> Void
    let onExit: () -> Void

    @StateObject private var controller: GameController

    init(player1: String, player2: String, cpu: CPUDifficulty?, rules: MatchRules,
         onFinish: @escaping (MatchResult) -> Void, onExit: @escaping () -> Void) {
        self.player1 = player1
        self.player2 = player2
        self.cpu = cpu
        self.rules = rules
        self.onFinish = onFinish
        self.onExit = onExit
        _controller = StateObject(wrappedValue: GameController(cpu: cpu, rules: rules))
    }

    /// CPU 対戦では人は下側の 1 人だけなので、上側の表示も下から読める向きにする
    private var isCPUMatch: Bool { cpu != nil }
    @Environment(\.scenePhase) private var scenePhase

    /// 2 人対戦では両プレイヤーから読めるよう横向き（得点の数字と同じく反時計回りに 90°）。
    /// CPU 対戦では人の向き
    private var overlayRotation: Double { isCPUMatch ? 0 : -90 }

    // 得点の列の位置（盤面座標）
    private let sideColumnX: CGFloat = 64.5

    /// 得点の間に出す情報：時間制なら残り時間、先取点の試合なら何点先取か
    private var scoreInfo: ScoreBoard.Info {
        if let seconds = controller.remainingSeconds {
            return .countdown(seconds: seconds, overtime: controller.isSuddenDeath)
        }
        return .points(rules.targetScore ?? 10)
    }

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: Board.size)
            let midY = Board.center.y

            ZStack(alignment: .topLeading) {
                // 台とマレット・パック（速いショットやゴールで揺れる）
                ZStack {
                    GameTableView(showsTopPauseBase: !isCPUMatch)
                    GameViewRepresentable(controller: controller)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .modifier(ShakeEffect(amount: space.length(9) * controller.shakeStrength,
                                      animatableData: CGFloat(controller.shakeCount)))
                .animation(.linear(duration: 0.35), value: controller.shakeCount)

                // スロー再生中は台を少し暗くする
                if controller.isReplaying {
                    Color.black.opacity(0.12)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .allowsHitTesting(false)
                    ReplayLabel(space: space)
                        .rotationEffect(.degrees(overlayRotation))
                        .position(space.point(Board.center.x, Board.center.y))
                }

                // 試合開始のカウントダウン（3・2・1 → GO!）
                CountdownOverlay(clock: controller.countdown,
                                 serveTowardBottom: controller.firstServeTowardBottom,
                                 rotation: overlayRotation,
                                 space: space)

                // 名前（プレートの白い面）
                PlayerNameLabel(name: player1, space: space)
                    .rotationEffect(.degrees(isCPUMatch ? 0 : 180))
                    .position(space.point(Board.center.x, 182.5))
                PlayerNameLabel(name: player2, space: space)
                    .position(space.point(Board.center.x, 2 * midY - 182.5))

                // 得点（間に残り時間か先取点）
                ScoreBoard(score1: controller.score1, score2: controller.score2,
                           info: scoreInfo, space: space)
                    .position(space.point(sideColumnX, midY))

                // GOAL! などの知らせ
                if let banner = controller.banner {
                    bannerView(banner, space: space)
                        .rotationEffect(.degrees(overlayRotation))
                        .position(space.point(Board.center.x, Board.center.y))
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }

                // 中断ボタン（右上が上側、左下が下側のプレイヤー用）。CPU 対戦では CPU 側（上）は出さない
                if !isCPUMatch {
                    PauseCircleButton(space: space) { controller.pause() }
                        .position(space.point(PauseButtonPosition.top))
                        .disabled(controller.isPaused)
                }
                PauseCircleButton(space: space) { controller.pause() }
                    .position(space.point(PauseButtonPosition.bottom))
                    .disabled(controller.isPaused)

                if controller.isPaused {
                    Color.black.opacity(0.45)
                        .frame(width: geo.size.width, height: geo.size.height)
                    PauseMenu(space: space,
                              onResume: { controller.resume() },
                              onExit: onExit)
                        .rotationEffect(.degrees(overlayRotation))
                        .position(space.containerCenter)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: controller.banner)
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

    @ViewBuilder
    private func bannerView(_ banner: GameController.Banner, space: BoardSpace) -> some View {
        switch banner {
        case .goal(let player1Scored):
            MatchBanner(title: "GOAL!",
                        subtitle: player1Scored ? player1 : player2,
                        color: player1Scored ? Palette.redLight : Palette.blueLight,
                        space: space)
        case .suddenDeath:
            MatchBanner(title: "延長戦", subtitle: "次の 1 点で勝ち", color: .yellow, space: space)
        case .timeUp:
            MatchBanner(title: "TIME UP", subtitle: nil, color: .white, space: space)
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
