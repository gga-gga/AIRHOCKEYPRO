import SwiftUI

/// 結果画面（CPU 対戦）。2 人対戦では TwoPlayerResultView を出す（効果音と曲の流れは同じ）。
/// 初期画面と同じく、赤（プレイヤー1）は左から、青（プレイヤー2）は右から差し込む斜めの帯。
///
/// - 勝った側は大きな帯に WIN と名前（長い名前は 2 行に折り返す）
/// - その下に得点（対戦画面の得点の列を横にしたもの）
/// - 負けた側は細く暗い帯に LOSE と名前。いちばん下に HOME
/// - 出てくるときは、勝った側の帯が差し込み → WIN（帯の中で輪が広がる）→ 得点 → 負けた側の帯 → HOME の順
struct ResultView: View {
    let result: MatchResult
    let onBack: () -> Void

    @State private var startDate = Date()
    @State private var isSettled = false

    private var player1Won: Bool { result.score1 > result.score2 }

    /// 出てくるアニメーションが終わる時刻
    private static let introLength = 1.6
    /// WIN が飛び出す時刻
    private static let winPopTime = 0.25
    /// 得点が出る時刻
    private static let scorePopTime = 0.45
    /// 結果の曲を鳴らし始める時刻（WIN の音が鳴り終わってから）
    private static let musicDelay = 1.6

    // 帯の位置（900 x 1300 の座標）
    private static let winnerBand: ClosedRange<CGFloat> = 280...680
    private static let loserBand: ClosedRange<CGFloat> = 830...970

    var body: some View {
        Group {
            if result.isTwoPlayer {
                // 2 人対戦は、上下の端の 2 人それぞれに向けた画面
                TwoPlayerResultView(result: result, onBack: onBack)
            } else {
                ArenaScreen { space in
                    TimelineView(.animation(paused: isSettled)) { timeline in
                        let t = isSettled ? Self.introLength : timeline.date.timeIntervalSince(startDate)
                        content(space, t: t)
                    }
                }
            }
        }
        .onAppear {
            startDate = Date()
            // 帯が差し込む → WIN → 得点、の動きに合わせて鳴らす（2 人対戦の画面も同じ時刻）
            SoundPlayer.shared.play(.whoosh)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.winPopTime) { SoundPlayer.shared.play(.win) }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.scorePopTime) { SoundPlayer.shared.play(.resultScore) }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.introLength) { isSettled = true }
        }
        // WIN の音が鳴り終わってから結果の曲（すぐ HOME を押したら鳴らさない）
        .task {
            try? await Task.sleep(for: .seconds(Self.musicDelay))
            if !Task.isCancelled { BGMPlayer.shared.play(.result) }
        }
    }

    private func content(_ space: BoardSpace, t: Double) -> some View {
        ZStack(alignment: .topLeading) {
            ScreenTitle(text: "GAME SET", space: space)
                .opacity(Ease.clamp(t / 0.2))
                .position(space.point(450, 170))

            winnerSide(space, t: t)
            loserSide(space, t: t)

            ScorePair(score1: result.score1, score2: result.score2, space: space)
                .scaleEffect(1.15 * (0.6 + 0.4 * Ease.outBack(Ease.clamp((t - Self.scorePopTime) / 0.3))))
                .opacity(Ease.clamp((t - Self.scorePopTime) / 0.12))
                .position(space.point(450, 752))

            let buttonT = Ease.clamp((t - 0.9) / 0.3)
            let winnerDark = player1Won ? Palette.redDark : Palette.blueDark
            BigCapsuleButton(title: "HOME", left: winnerDark, right: winnerDark, space: space, action: onBack)
                .opacity(buttonT)
                .offset(y: space.length(20 * (1 - Ease.outCubic(buttonT))))
                .position(space.point(450, 1130))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    /// 帯が画面の外から差し込むときのずれ（盤面座標）
    private func slideOffset(fromLeft: Bool, progress: Double) -> CGFloat {
        let remaining = 1 - Ease.outCubic(progress)
        return (fromLeft ? -1 : 1) * 950 * remaining
    }

    // MARK: - 勝った側

    private func winnerSide(_ space: BoardSpace, t: Double) -> some View {
        let fromLeft = player1Won
        let band = Self.winnerBand
        let slideT = Ease.clamp(t / 0.3)
        let winT = Ease.clamp((t - Self.winPopTime) / 0.26)
        let nameT = Ease.clamp((t - 0.4) / 0.3)
        let name = player1Won ? result.player1 : result.player2
        let winCenter = CGPoint(x: 450, y: 420)

        return ZStack(alignment: .topLeading) {
            SlantedBand(top: band.lowerBound, bottom: band.upperBound, fromLeft: fromLeft,
                        color: player1Won ? Palette.redDark : Palette.blueDark, space: space) {
                BandWatermark(text: player1Won ? "1P" : "2P", size: 440, space: space)
                    .position(space.point(fromLeft ? 720 : 180, 490))
                // WIN と同時に、帯の中で輪が広がる
                ForEach(0..<2, id: \.self) { i in
                    let w = Ease.clamp((t - 0.25 - Double(i) * 0.12) / 0.7)
                    if w > 0 && w < 1 {
                        let r = 40 + 560 * Ease.outCubic(w)
                        Circle()
                            .stroke(.white.opacity(0.6), lineWidth: space.length(18 * (1 - w)))
                            .frame(width: space.length(r * 2), height: space.length(r * 2))
                            .opacity(1 - w)
                            .position(space.point(winCenter.x, winCenter.y))
                    }
                }
            }

            // 大きく飛び込んで少し縮んで止まる
            CenteredText(text: "WIN", font: AppFont.teko(size: space.length(220), weight: 700), color: .white)
                .fixedSize()
                .shadow(color: .black.opacity(0.45), radius: space.length(6),
                        x: space.length(5), y: space.length(5))
                .scaleEffect(1.7 - 0.7 * Ease.outBack(winT))
                .opacity(Ease.clamp((t - 0.25) / 0.06))
                .position(space.point(winCenter.x, winCenter.y))

            NamePlate(name: name, stripe: player1Won ? Palette.redLight : Palette.blueLight,
                      size: CGSize(width: 640, height: 104), space: space)
                .opacity(nameT)
                .offset(y: space.length(16 * (1 - Ease.outCubic(nameT))))
                .position(space.point(450, 595))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .offset(x: space.length(slideOffset(fromLeft: fromLeft, progress: slideT)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) 勝ち")
    }

    // MARK: - 負けた側

    private func loserSide(_ space: BoardSpace, t: Double) -> some View {
        let fromLeft = !player1Won
        let band = Self.loserBand
        let midY = (band.lowerBound + band.upperBound) / 2
        let slideT = Ease.clamp((t - 0.55) / 0.3)
        let name = player1Won ? result.player2 : result.player1

        return ZStack(alignment: .topLeading) {
            SlantedBand(top: band.lowerBound, bottom: band.upperBound, fromLeft: fromLeft,
                        color: player1Won ? Palette.blueDark : Palette.redDark, dimmed: true, space: space) {
                EmptyView()
            }

            // LOSE は切り口の側、名前はその反対側
            CenteredText(text: "LOSE", font: AppFont.teko(size: space.length(76), weight: 600),
                         color: .white.opacity(0.45))
                .fixedSize()
                .position(space.point(fromLeft ? 770 : 130, midY))

            NamePlate(name: name, stripe: player1Won ? Palette.blueLight : Palette.redLight,
                      size: CGSize(width: 540, height: 84), space: space)
                .overlay(RoundedRectangle(cornerRadius: space.length(10)).fill(.black.opacity(0.35)))
                .position(space.point(fromLeft ? 380 : 520, midY))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .opacity(slideT > 0 ? 1 : 0)
        .offset(x: space.length(slideOffset(fromLeft: fromLeft, progress: slideT)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) 負け")
    }
}
