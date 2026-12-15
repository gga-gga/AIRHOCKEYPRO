import SwiftUI

/// 対戦画面（Android 版 GameActivity。中断画面は iOS 版で作り直した PauseOverlay）。
/// 地は PlayBackground、台は GameTableView がコードで描き、その上にマレットとパック（GameView）、
/// さらに得点・名前・中断ボタンを重ねる。
/// iPad を机に置いて向かい合って遊ぶ前提で、プレイヤー1（赤・上）の名前は上下反転。
struct GameScreen: View {
    let player1: String
    let player2: String
    /// CPU 対戦のときの CPU の強さ（上側・赤が CPU）。nil なら 2 人対戦
    let cpu: CPUDifficulty?
    let rules: MatchRules
    let onFinish: (MatchResult) -> Void
    /// 中断画面の HOME（試合をやめる。結果は記録しない）
    let onExit: () -> Void
    /// 中断画面の RETRY（同じ顔ぶれ・ルールで最初から。結果は記録しない）
    let onRetry: () -> Void

    @StateObject private var controller: GameController
    /// 対戦カードの最後に VS が迫ってきて白く埋まった画面から、白がほどけて盤面を出す（1 → 0）
    @State private var cover: Double = 1

    init(player1: String, player2: String, cpu: CPUDifficulty?, rules: MatchRules,
         onFinish: @escaping (MatchResult) -> Void, onExit: @escaping () -> Void,
         onRetry: @escaping () -> Void) {
        self.player1 = player1
        self.player2 = player2
        self.cpu = cpu
        self.rules = rules
        self.onFinish = onFinish
        self.onExit = onExit
        self.onRetry = onRetry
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

    /// 先取点の試合で、次の 1 点で勝ちが決まる側（その側の得点のカプセルを光らせる）
    private var matchPoint: ScoreBoard.MatchPoint {
        guard rules.targetScore != nil else { return .none }
        let s1 = controller.score1, s2 = controller.score2
        // 勝ちが決まったあとは「あと 1 点」ではない（そのまま調べると、決まった得点からはどちらに 1 点足しても
        // 「決まる」になり、両方のカプセルが光ってしまう）
        guard !controller.isMatchOver,
              !rules.isDecided(score1: s1, score2: s2, inSuddenDeath: false) else { return .none }
        return ScoreBoard.MatchPoint(
            red: rules.isDecided(score1: s1 + 1, score2: s2, inSuddenDeath: false),
            blue: rules.isDecided(score1: s1, score2: s2 + 1, inSuddenDeath: false))
    }

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: Board.size)
            let midY = Board.center.y

            ZStack(alignment: .topLeading) {
                // 台の後ろの地（揺らさない）
                PlayBackground()
                    .frame(width: geo.size.width, height: geo.size.height)

                // 台とマレット・パック（ゴールで揺れる）
                ZStack {
                    GameTableView(showsTopPauseBase: !isCPUMatch)
                    GameViewRepresentable(controller: controller)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .shakesWithTable(strength: controller.shakeStrength, count: controller.shakeCount, space: space)

                // 試合開始のカウントダウン（3・2・1 → GO!）
                CountdownOverlay(clock: controller.countdown,
                                 serveTowardBottom: controller.firstServeTowardBottom,
                                 rotation: overlayRotation,
                                 space: space)

                // 名前（プレートの白い面）。名前・得点・中断ボタンは台の枠に載っているので、台と一緒に揺らす
                PlayerNameLabel(name: player1, space: space)
                    .rotationEffect(.degrees(isCPUMatch ? 0 : 180))
                    .position(space.point(Board.center.x, 182.5))
                    .shakesWithTable(strength: controller.shakeStrength, count: controller.shakeCount, space: space)
                PlayerNameLabel(name: player2, space: space)
                    .position(space.point(Board.center.x, 2 * midY - 182.5))
                    .shakesWithTable(strength: controller.shakeStrength, count: controller.shakeCount, space: space)

                // 得点（間に残り時間か先取点）
                ScoreBoard(score1: controller.score1, score2: controller.score2,
                           info: scoreInfo, matchPoint: matchPoint, space: space)
                    .position(space.point(sideColumnX, midY))
                    .shakesWithTable(strength: controller.shakeStrength, count: controller.shakeCount, space: space)

                // GOAL!・延長戦・TIME UP の知らせと、ゴール後のスロー再生
                CalloutOverlay(clock: controller.callout, player1: player1, player2: player2,
                               rotation: overlayRotation, space: space)

                // 中断から再開するときの 3・2・1（パックは止めたまま）
                ResumeOverlay(clock: controller.resumeClock, rotation: overlayRotation, space: space)

                // 中断ボタン（右上が上側、左下が下側のプレイヤー用。長押しで中断）。CPU 対戦では CPU 側（上）は出さない。
                // 上の人のボタンは、横に出す文字が上の人から読めるよう 180° 回す
                let canPress = !controller.isPaused && !controller.isMatchOver
                if !isCPUMatch {
                    PauseCircleButton(space: space, color: Palette.redDark, isEnabled: canPress,
                                      isReserved: controller.reservedTop) { controller.requestPause(by: .top) }
                        .rotationEffect(.degrees(180))
                        .position(space.point(PauseButtonPosition.top))
                        .shakesWithTable(strength: controller.shakeStrength, count: controller.shakeCount, space: space)
                }
                PauseCircleButton(space: space, color: Palette.blueDark, isEnabled: canPress,
                                  isReserved: controller.reservedBottom) { controller.requestPause(by: .bottom) }
                    .position(space.point(PauseButtonPosition.bottom))
                    .shakesWithTable(strength: controller.shakeStrength, count: controller.shakeCount, space: space)

                if controller.isPaused {
                    PauseOverlay(controller: controller, player1: player1, player2: player2,
                                 isCPUMatch: isCPUMatch, rules: rules, space: space,
                                 onRetry: onRetry, onExit: onExit)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .overlay(Color.white.opacity(cover).allowsHitTesting(false))
        .ignoresSafeArea()
        .defersSystemGestures(on: .all)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            controller.onFinish = { s1, s2 in
                onFinish(MatchResult(player1: player1, player2: player2, score1: s1, score2: s2,
                                     isTwoPlayer: !isCPUMatch))
            }
            controller.start()
            withAnimation(.easeOut(duration: 0.3)) { cover = 0 }
        }
        .onChange(of: scenePhase) { _, phase in
            // ホームに戻ったり通知センターを開いたりしたら一時停止
            if phase != .active {
                controller.pause()
            }
        }
    }
}
