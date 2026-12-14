import SwiftUI

/// 1試合の結果
struct MatchResult: Equatable {
    let player1: String
    let player2: String
    let score1: Int
    let score2: Int
    /// 2 人対戦（結果画面を 2 人それぞれに向ける）。CPU 対戦なら false
    var isTwoPlayer = false
}

/// 画面遷移（Android 版の各 Activity に相当）
enum Screen: Equatable {
    case title                                  // タイトル（起動したときだけ。iOS 版で追加）
    case menu                                   // MainActivity
    case intro(player1: String, player2: String, cpu: CPUDifficulty?, rules: MatchRules) // 対戦カード（iOS 版で追加）
    case ready(player1: String, player2: String, rules: MatchRules) // 2 人対戦の準備（タブレットを 2 人の間に置く。対戦カードの前。iOS 版で追加）
    case game(player1: String, player2: String, cpu: CPUDifficulty?, rules: MatchRules) // GameActivity
    case result(MatchResult)                    // ResultActivity
    case history                                // HistoryActivity
    case tutorial                               // 遊び方（iOS 版で追加）
}

struct ContentView: View {
    @State private var screen: Screen = .title
    /// 画面の切り替えの帯（CurtainOverlay）が始まった時刻。出ていなければ nil
    @State private var curtainStart: Date?
    /// その帯の色
    @State private var curtainStyle: Curtain.Style = .team
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            screens
            if let start = curtainStart {
                CurtainOverlay(start: start, style: curtainStyle)
                    .ignoresSafeArea()
            }
        }
        // アプリが裏に回ったら BGM を止め、戻ったら続きから（試合中は一時停止のまま）。
        // 効果音のエンジンも裏では止めておく
        .onChange(of: scenePhase) { _, phase in
            BGMPlayer.shared.setAppActive(phase == .active)
            SoundPlayer.shared.setAppActive(phase == .active)
        }
        .statusBarHidden()
        .preferredColorScheme(.light)
    }

    /// タイトル → HOME、結果 → HOME、HOME と履歴の行き来、HOME → 準備画面（2 人対戦）は、斜めの帯が横切って画面を替える（iOS 版で追加）。
    /// 帯が画面を覆いきったところ（style.swapTime）で替える。帯が出ている間の次の切り替えは受けつけない。
    /// HOME → 準備画面だけは黒い幕（style: .dark）
    private func switchWithCurtain(to next: Screen, whoosh: Bool = true, style: Curtain.Style = .team) {
        guard curtainStart == nil else { return }
        if whoosh { SoundPlayer.shared.play(.whoosh) }
        curtainStyle = style
        curtainStart = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + style.swapTime) { screen = next }
        DispatchQueue.main.asyncAfter(deadline: .now() + style.length) { curtainStart = nil }
    }

    @ViewBuilder private var screens: some View {
        Group {
            switch screen {
            case .title:
                // タイトルは押したときに自分で「シュッ」を鳴らす
                TitleView(onStart: { switchWithCurtain(to: .menu, whoosh: false) })

            case .menu:
                MenuView(
                    onStart: { p1, p2, cpu, rules in
                        // 2 人対戦では、まずタブレットを 2 人の間に置く時間を取ってから対戦カードへ（準備画面へは黒い幕で替える。
                        // これから対戦が始まる緊張感を出すため、赤と青ではなく黒を基調に）。
                        // CPU 対戦の対戦カードは帯が差し込む演出から始まるので、帯で隠さずにそのまま替える
                        if cpu == nil {
                            switchWithCurtain(to: .ready(player1: p1, player2: p2, rules: rules), style: .dark)
                        } else {
                            screen = .intro(player1: p1, player2: p2, cpu: cpu, rules: rules)
                        }
                    },
                    onShowHistory: { switchWithCurtain(to: .history) },
                    onShowTutorial: { switchWithCurtain(to: .tutorial) }
                )

            case let .intro(p1, p2, cpu, rules):
                MatchIntroView(player1: p1, player2: p2, cpu: cpu, rules: rules) {
                    screen = .game(player1: p1, player2: p2, cpu: cpu, rules: rules)
                }

            case let .ready(p1, p2, rules):
                ReadyView(player1: p1, player2: p2) {
                    screen = .intro(player1: p1, player2: p2, cpu: nil, rules: rules)
                }

            case let .game(p1, p2, cpu, rules):
                GameScreen(
                    player1: p1,
                    player2: p2,
                    cpu: cpu,
                    rules: rules,
                    onFinish: { result in
                        HistoryStore.add(result)
                        screen = .result(result)
                    },
                    // やめたら帯で HOME へ。やり直すときは対戦カードからもう一度（どちらも結果は記録しない）
                    onExit: { switchWithCurtain(to: .menu) },
                    onRetry: {
                        BGMPlayer.shared.stop(fade: 0.3)
                        screen = .intro(player1: p1, player2: p2, cpu: cpu, rules: rules)
                    }
                )

            case let .result(result):
                ResultView(result: result, onBack: { switchWithCurtain(to: .menu) })

            case .history:
                HistoryView(onBack: { switchWithCurtain(to: .menu) })

            case .tutorial:
                TutorialScreen(onExit: { switchWithCurtain(to: .menu) })
            }
        }
    }
}
