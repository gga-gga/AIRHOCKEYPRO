import SwiftUI

/// 結果画面。2 人対戦も CPU 対戦も、ResultBandsView の同じ作り（両端の帯に WIN / LOSE と名前・得点、
/// 真ん中に GAME SET とセンターサークルの丸い HOME）。ここでは効果音と結果の曲を、動きに合わせて鳴らす
struct ResultView: View {
    let result: MatchResult
    let onBack: () -> Void

    /// WIN が飛び出す時刻
    private static let winPopTime = ResultBandsView.winPopTime
    /// 得点が出る時刻
    private static let scorePopTime = ResultBandsView.scorePopTime
    /// 結果の曲を鳴らし始める時刻（WIN の音が鳴り終わってから）
    private static let musicDelay = 1.6

    var body: some View {
        ResultBandsView(result: result, onBack: onBack)
            .onAppear {
                // 帯が差し込む → WIN → 得点、の動きに合わせて鳴らす
                SoundPlayer.shared.play(.whoosh)
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.winPopTime) { SoundPlayer.shared.play(.win) }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.scorePopTime) { SoundPlayer.shared.play(.resultScore) }
            }
            // WIN の音が鳴り終わってから結果の曲（すぐ HOME を押したら鳴らさない）
            .task {
                try? await Task.sleep(for: .seconds(Self.musicDelay))
                if !Task.isCancelled { BGMPlayer.shared.play(.result) }
            }
    }
}
