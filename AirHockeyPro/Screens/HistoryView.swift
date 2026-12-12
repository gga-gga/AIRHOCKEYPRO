import SwiftUI

/// 対戦履歴画面。直近の試合を新しい順に並べる。
///
/// 1 試合は黒いカプセルに赤と青（対戦画面の得点の色）を並べ、名前と得点（7 セグ）を出す。
/// 勝った側は明るく WIN を付け、負けた側は暗くする。左上の丸いボタンで戻る
struct HistoryView: View {
    let onBack: () -> Void

    /// 新しい順に表示
    @State private var records: [MatchRecord] = HistoryStore.load().reversed()
    @State private var appeared = false

    // 1 行の大きさ（900 x 1300 の座標）
    private static let rowWidth: CGFloat = 700
    private static let cardHeight: CGFloat = 108
    private static let rowSpacing: CGFloat = 26
    /// 一覧を出す縦の範囲
    private static let listTop: CGFloat = 270
    private static let listBottom: CGFloat = 1290

    var body: some View {
        ArenaScreen { space in
            ScreenTitle(text: "HISTORY", space: space)
                .position(space.point(450, 180))

            Group {
                if records.isEmpty {
                    VStack(spacing: space.length(14)) {
                        CenteredText(text: "NO MATCHES YET", font: AppFont.teko(size: space.length(80), weight: 600),
                                     color: Palette.frame)
                        Text("まだ対戦履歴はありません")
                            .font(Font(AppFont.japanese(size: space.length(24)) as CTFont))
                            .foregroundStyle(Palette.background)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: space.length(Self.rowSpacing)) {
                            ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                                row(record, space: space)
                                    .opacity(appeared ? 1 : 0)
                                    .offset(x: appeared ? 0 : space.length(60))
                                    .animation(.spring(response: 0.45, dampingFraction: 0.8)
                                                .delay(Double(index) * 0.07), value: appeared)
                            }
                        }
                        .padding(.vertical, space.length(24))
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .frame(width: space.length(Board.size.width), height: space.length(Self.listBottom - Self.listTop))
            .position(space.point(450, (Self.listTop + Self.listBottom) / 2))

            CircleIconButton(systemName: "arrow.left", accessibilityLabel: "戻る", space: space, action: onBack)
                .position(space.point(80, 84))
        }
        .onAppear {
            appeared = true
            BGMPlayer.shared.play(.menu)   // HOME から来たときは同じ曲が続く
        }
    }

    private func row(_ record: MatchRecord, space: BoardSpace) -> some View {
        let player1Won = record.score1 > record.score2
        return VStack(alignment: .leading, spacing: space.length(6)) {
            CenteredText(text: HistoryStore.dateFormatter.string(from: record.date),
                         font: AppFont.teko(size: space.length(30)), color: Palette.background)
                .padding(.leading, space.length(24))

            HStack(spacing: space.length(10)) {
                pill(name: record.player1, score: record.score1, won: player1Won,
                     color: Palette.redDark, scoreOnRight: true, space: space)
                pill(name: record.player2, score: record.score2, won: !player1Won,
                     color: Palette.blueDark, scoreOnRight: false, space: space)
            }
            .padding(space.length(10))
            .frame(width: space.length(Self.rowWidth), height: space.length(Self.cardHeight))
            .background(
                Capsule().fill(.black)
                    .shadow(color: .black.opacity(0.5), radius: space.length(7))
            )
        }
        .frame(width: space.length(Self.rowWidth))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(record.displayText.replacingOccurrences(of: "\n", with: "、"))
    }

    /// 片方の側（赤は名前が左・得点が右、青は得点が左・名前が右で、得点が中央に寄る）
    private func pill(name: String, score: Int, won: Bool, color: Color,
                      scoreOnRight: Bool, space: BoardSpace) -> some View {
        let textColor: Color = won ? .white : .white.opacity(0.55)
        let alignment: HorizontalAlignment = scoreOnRight ? .leading : .trailing

        let label = VStack(alignment: alignment, spacing: 0) {
            if won {
                CenteredText(text: "WIN", font: AppFont.teko(size: space.length(22), weight: 700), color: .white)
                    .frame(height: space.length(18))
            }
            CenteredText(text: name, font: AppFont.teko(size: space.length(48)), color: textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))

        let digits = SevenSegmentNumber(value: score, space: space, upright: true, height: 56, color: textColor)

        return HStack(spacing: space.length(12)) {
            if scoreOnRight {
                label
                digits
            } else {
                digits
                label
            }
        }
        .padding(.horizontal, space.length(30))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Capsule().fill(color)
                .overlay(Capsule().fill(.black.opacity(won ? 0 : 0.5)))
        )
    }
}
