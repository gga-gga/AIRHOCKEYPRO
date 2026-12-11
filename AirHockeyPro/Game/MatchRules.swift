import Foundation

/// 試合の長さ（何点先取か、または時間制か）
enum MatchLength: String, CaseIterable, Identifiable {
    case points5
    case points7
    case points10
    case time30s
    case time60s
    case time90s

    var id: String { rawValue }

    /// 先取の試合
    static let pointCases: [MatchLength] = [.points5, .points7, .points10]
    /// 時間制の試合
    static let timeCases: [MatchLength] = [.time30s, .time60s, .time90s]

    var displayName: String {
        if let target = targetScore { return "\(target)点" }
        return clockText
    }

    /// 先取点。時間制なら nil
    var targetScore: Int? {
        switch self {
        case .points5: return 5
        case .points7: return 7
        case .points10: return 10
        case .time30s, .time60s, .time90s: return nil
        }
    }

    /// 制限時間（秒）。先取点の試合なら nil
    var timeLimit: Int? {
        switch self {
        case .time30s: return 30
        case .time60s: return 60
        case .time90s: return 90
        case .points5, .points7, .points10: return nil
        }
    }

    /// 7 セグで出す値（先取点なら "10"、時間制なら "1:30"）
    var clockText: String {
        if let target = targetScore { return "\(target)" }
        let seconds = timeLimit ?? 0
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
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
