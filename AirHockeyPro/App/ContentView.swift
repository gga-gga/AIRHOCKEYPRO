import SwiftUI

/// 1試合の結果
struct MatchResult: Equatable {
    let player1: String
    let player2: String
    let score1: Int
    let score2: Int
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
}

struct ContentView: View {
    @State private var screen: Screen = .title
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch screen {
            case .title:
                TitleView(onStart: { screen = .menu })

            case .menu:
                MenuView(
                    onStart: { p1, p2, cpu, rules in
                        // 2 人対戦では、まずタブレットを 2 人の間に置く時間を取ってから対戦カードへ
                        screen = cpu == nil ? .ready(player1: p1, player2: p2, rules: rules)
                                            : .intro(player1: p1, player2: p2, cpu: cpu, rules: rules)
                    },
                    onShowHistory: { screen = .history }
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
                    onExit: { screen = .menu }
                )

            case let .result(result):
                ResultView(result: result, onBack: { screen = .menu })

            case .history:
                HistoryView(onBack: { screen = .menu })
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
}
