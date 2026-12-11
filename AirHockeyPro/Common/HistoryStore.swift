import Foundation

/// 対戦履歴（Android 版の HistoryManager に相当）。直近 5 試合を UserDefaults に保存する。
struct MatchRecord: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let player1: String
    let player2: String
    let score1: Int
    let score2: Int

    var displayText: String {
        "\(HistoryStore.dateFormatter.string(from: date))\n\(player1) vs \(player2)\nScore: \(score1) - \(score2)"
    }
}

enum HistoryStore {
    private static let key = "game_history"
    private static let maxCount = 5

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    /// 古い順
    static func load() -> [MatchRecord] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let records = try? JSONDecoder().decode([MatchRecord].self, from: data) else {
            return []
        }
        return records
    }

    static func add(_ result: MatchResult) {
        var records = load()
        records.append(MatchRecord(date: Date(),
                                   player1: result.player1,
                                   player2: result.player2,
                                   score1: result.score1,
                                   score2: result.score2))
        if records.count > maxCount {
            records.removeFirst(records.count - maxCount)
        }
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
