import Foundation

/// 試合の長さ（何点先取か、または時間制か）
enum MatchLength: String, CaseIterable, Identifiable {
    case points5
    case points7
    case points10
    case time2min

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .points5: return "5点"
        case .points7: return "7点"
        case .points10: return "10点"
        case .time2min: return "2分"
        }
    }

    /// 先取点。時間制なら nil
    var targetScore: Int? {
        switch self {
        case .points5: return 5
        case .points7: return 7
        case .points10: return 10
        case .time2min: return nil
        }
    }

    /// 制限時間（秒）。先取点の試合なら nil
    var timeLimit: Int? {
        self == .time2min ? 120 : nil
    }
}

/// 試合のルール
struct MatchRules: Equatable {
    var length: MatchLength = .points10
    /// 先取点の試合で、あと 1 点同士（10 点先取なら 9 対 9）になったら 2 点差がつくまで続ける
    var deuce = false

    var targetScore: Int? { length.targetScore }
    var timeLimit: Int? { length.timeLimit }

    /// 得点が入ったあと、試合が決まったか。
    /// 時間制では、時間切れで同点のときの延長戦（次の 1 点で勝ち）の得点だけで決まる
    func isDecided(score1: Int, score2: Int, inSuddenDeath: Bool) -> Bool {
        guard let target = targetScore else { return inSuddenDeath }
        guard max(score1, score2) >= target else { return false }
        return !deuce || abs(score1 - score2) >= 2
    }
}
