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
    case game(player1: String, player2: String, cpu: CPUDifficulty?, rules: MatchRules) // GameActivity
    case result(MatchResult)                    // ResultActivity
    case history                                // HistoryActivity
}

struct ContentView: View {
    @State private var screen: Screen = .title

    var body: some View {
        Group {
            switch screen {
            case .title:
                TitleView(onStart: { screen = .menu })

            case .menu:
                MenuView(
                    onStart: { p1, p2, cpu, rules in
                        screen = .intro(player1: p1, player2: p2, cpu: cpu, rules: rules)
                    },
                    onShowHistory: { screen = .history }
                )

            case let .intro(p1, p2, cpu, rules):
                MatchIntroView(player1: p1, player2: p2, cpu: cpu, rules: rules) {
                    screen = .game(player1: p1, player2: p2, cpu: cpu, rules: rules)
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
        .statusBarHidden()
        .preferredColorScheme(.light)
    }
}
