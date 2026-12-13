import SwiftUI

/// GOAL!・延長戦（OVERTIME）・TIME UP・MATCH POINT の知らせと、ゴール後のスロー再生の表示。
/// カウントダウンと同じく経過時間だけから描くので、一時停止すると表示も止まる。
///
/// 知らせは、盤面を横切る黒い帯が左右へ伸び、大きな文字が飛び込んでくる。
/// 帯には光が一度走り、終わりは帯が上下から閉じて消える。
/// GOAL! はさらに、決めた側の色で盤面が光り、入ったゴールから衝撃の輪が広がる。
struct CalloutOverlay: View {
    @ObservedObject var clock: GameController.CalloutClock
    let player1: String
    let player2: String
    /// 文字の向き（2 人対戦は得点と同じ横向き、CPU 対戦は 0）
    let rotation: Double
    let space: BoardSpace

    /// 得点板の赤・青のカプセルの中心（盤面座標。MATCH POINT の輪をここから広げる）。
    /// 得点板は x 64.5 の列の真ん中にあり、カプセルの中心は盤面の中心から上下に 155.5
    private static let scoreColumnX: CGFloat = 64.5
    private static let scorePillOffset: CGFloat = 155.5

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let replay = clock.replay {
                ReplayOverlay(replay: replay, rotation: rotation, space: space)
            }
            if let banner = clock.banner {
                bannerView(banner)
            }
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func bannerView(_ banner: GameController.Banner) -> some View {
        switch banner {
        case .goal(let player1Scored):
            Callout(title: "GOAL!",
                    subtitle: player1Scored ? player1 : player2,
                    accent: player1Scored ? Palette.redLight : Palette.blueLight,
                    flash: true,
                    // 入ったゴール（赤が決めたら下のゴール）から輪を広げる
                    waveOrigin: CGPoint(x: Board.center.x,
                                        y: player1Scored ? Board.playBottom : Board.playTop),
                    t: clock.elapsed, duration: clock.duration,
                    rotation: rotation, space: space)
        case .suddenDeath:
            Callout(title: "OVERTIME", subtitle: "次の 1 点で勝ち",
                    accent: Callout.overtimeColor, flash: true, waveOrigin: Board.center,
                    t: clock.elapsed, duration: clock.duration,
                    rotation: rotation, space: space)
        case .timeUp:
            Callout(title: "TIME UP", subtitle: nil,
                    accent: .white, flash: false, waveOrigin: Board.center,
                    t: clock.elapsed, duration: clock.duration,
                    rotation: rotation, space: space)
        case .matchPoint(let red, let blue):
            // 文字は MATCH POINT だけ。その側の色で、得点板の光っているカプセルから輪が広がる。両方なら黄色で真ん中から
            let both = red && blue
            Callout(title: "MATCH POINT", subtitle: nil,
                    accent: both ? Callout.overtimeColor : (red ? Palette.redLight : Palette.blueLight),
                    flash: false,
                    waveOrigin: both ? Board.center
                        : CGPoint(x: Self.scoreColumnX,
                                  y: Board.center.y + (red ? -Self.scorePillOffset : Self.scorePillOffset)),
                    t: clock.elapsed, duration: clock.duration,
                    rotation: rotation, space: space)
        }
    }
}

// MARK: - 知らせ

private struct Callout: View {
    static let overtimeColor = Color(hex: 0xE8B400)

    let title: String
    let subtitle: String?
    let accent: Color
    /// 出た瞬間に盤面をアクセントの色で光らせるか
    let flash: Bool
    /// 衝撃の輪の中心（盤面座標）
    let waveOrigin: CGPoint
    let t: Double
    let duration: Double
    let rotation: Double
    let space: BoardSpace

    /// 帯の太さと、文字の向きに測った長さ（盤面の外へはみ出したぶんは隠れる）
    private static let bandHeight: CGFloat = 200
    private static let bandLength: CGFloat = 900
    /// 終わりの閉じるアニメーションの長さ
    private static let exitLength = 0.18

    var body: some View {
        let exit = duration.isFinite ? Ease.clamp((t - (duration - Self.exitLength)) / Self.exitLength) : 0

        ZStack(alignment: .topLeading) {
            // 盤面がアクセントの色で一瞬光る
            if flash {
                accent.opacity(0.4 * (1 - Ease.clamp(t / 0.4)))
            }

            // 衝撃の輪（少しずらして 2 重）
            ForEach(0..<2, id: \.self) { i in
                let w = Ease.clamp((t - Double(i) * 0.12) / 0.6)
                if w > 0 && w < 1 {
                    let r = 30 + 520 * Ease.outCubic(w)
                    Circle()
                        .stroke(accent, lineWidth: space.length(22 * (1 - w)))
                        .frame(width: space.length(r * 2), height: space.length(r * 2))
                        .opacity(1 - w)
                        .position(space.point(waveOrigin))
                }
            }

            band(exit: exit)
                .rotationEffect(.degrees(rotation))
                .position(space.point(Board.center))
        }
        .maskedToPlaySurface(space)
    }

    /// 帯と文字（文字の向きで描き、あとで回す）
    private func band(exit: Double) -> some View {
        let height = space.length(Self.bandHeight)
        let length = space.length(Self.bandLength)
        let hasSubtitle = subtitle != nil
        // 帯は 0.18 秒で左右へ伸び、終わりは上下から閉じる
        let open = Ease.outCubic(Ease.clamp(t / 0.18))
        let close = 1 - Ease.inCubic(exit)
        // 文字は大きく飛び込んで少し縮んで止まる
        let titleScale = 1.7 - 0.7 * Ease.outBack(Ease.clamp(t / 0.24))
        let titleAlpha = Ease.clamp(t / 0.06) * (1 - exit)
        // 名前などは少し遅れて下から
        let subT = Ease.clamp((t - 0.12) / 0.2)
        // 光は帯が伸びきってから一度だけ走る
        let shine = Ease.clamp((t - 0.15) / 0.35)

        return ZStack {
            ZStack {
                Color.black.opacity(0.72)
                if shine > 0 && shine < 1 {
                    LinearGradient(colors: [.white.opacity(0), .white.opacity(0.35), .white.opacity(0)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: space.length(90))
                        .rotationEffect(.degrees(20))
                        .offset(x: CGFloat(shine - 0.5) * length * 0.9)
                }
                VStack(spacing: 0) {
                    accent.frame(height: space.length(6))
                    Spacer(minLength: 0)
                    accent.frame(height: space.length(6))
                }
            }
            .frame(width: length, height: height)
            .clipped()
            .scaleEffect(x: open, y: close)

            CenteredText(text: title,
                         font: AppFont.teko(size: space.length(hasSubtitle ? 150 : 170), weight: 700),
                         color: accent)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: space.length(540), height: space.length(150))
                .shadow(color: .black.opacity(0.6), radius: space.length(4),
                        x: space.length(3), y: space.length(3))
                .scaleEffect(titleScale)
                .opacity(titleAlpha)
                .offset(y: space.length(hasSubtitle ? -22 : 0))

            if let subtitle {
                CenteredText(text: subtitle,
                             font: AppFont.teko(size: space.length(52), weight: 500),
                             color: .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: space.length(460), height: space.length(50))
                    .opacity(subT * (1 - exit))
                    .offset(y: space.length(62 + 20 * (1 - Ease.outCubic(subT))))
            }
        }
        .frame(width: length, height: height)
    }
}

// MARK: - スロー再生

/// スロー再生中：盤面を少し暗くし、決めた側の色の枠で囲む。
/// 横に「REPLAY」と再生の進み具合のバーを出す（中央のパックの動きを隠さないよう端に寄せる）
private struct ReplayOverlay: View {
    let replay: GameController.Replay
    let rotation: Double
    let space: BoardSpace

    var body: some View {
        let accent = replay.player1Scored ? Palette.redLight : Palette.blueLight
        // 枠とラベルは再生の最初でふわっと出る
        let appear = Ease.outCubic(Ease.clamp(replay.progress / 0.08))
        let rect = CGRect(x: Board.playLeft, y: Board.playTop,
                          width: Board.playRight - Board.playLeft,
                          height: Board.playBottom - Board.playTop)
        // 2 人対戦は右の端に縦向き、CPU 対戦は右の端に横向き
        let badgeCenter = rotation == 0
            ? CGPoint(x: Board.playRight - 110, y: Board.center.y)
            : CGPoint(x: Board.playRight - 62, y: Board.center.y)

        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.12)
                .maskedToPlaySurface(space)

            RoundedRectangle(cornerRadius: space.length(43))
                .strokeBorder(accent, lineWidth: space.length(8))
                .frame(width: space.length(rect.width), height: space.length(rect.height))
                .position(space.point(rect.midX, rect.midY))
                .opacity(appear)

            badge(accent: accent)
                .rotationEffect(.degrees(rotation))
                .opacity(appear)
                .position(space.point(badgeCenter))
        }
    }

    private func badge(accent: Color) -> some View {
        // 録画中のような赤い点の点滅
        let blink = sin(replay.progress * 40) > -0.3
        return VStack(spacing: space.length(6)) {
            HStack(spacing: space.length(8)) {
                Circle()
                    .fill(Palette.redLight)
                    .frame(width: space.length(14), height: space.length(14))
                    .opacity(blink ? 1 : 0.2)
                CenteredText(text: "REPLAY", font: AppFont.teko(size: space.length(40), weight: 600),
                             color: .white)
                    .fixedSize()
            }
            // 再生の進み具合
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.3))
                Capsule().fill(accent)
                    .frame(width: space.length(150) * CGFloat(replay.progress))
            }
            .frame(width: space.length(150), height: space.length(5))
            Text("タップでスキップ")
                .font(Font(AppFont.japanese(size: space.length(15)) as CTFont))
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding(.horizontal, space.length(18))
        .padding(.vertical, space.length(10))
        .background(RoundedRectangle(cornerRadius: space.length(16)).fill(.black.opacity(0.6)))
        .fixedSize()
    }
}

// MARK: - 共通

/// 演出のアニメーションの速さの変化（0〜1 → 0〜1）
enum Ease {
    static func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
    static func outCubic(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    static func inCubic(_ x: Double) -> Double { x * x * x }
    /// ゆっくり出て、ゆっくり止まる
    static func inOutCubic(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
    /// 少し行き過ぎてから戻る
    static func outBack(_ x: Double) -> Double {
        let c = 1.7
        return 1 + (c + 1) * pow(x - 1, 3) + c * pow(x - 1, 2)
    }
}

extension View {
    /// 白いプレイ面の内側だけに描く
    func maskedToPlaySurface(_ space: BoardSpace) -> some View {
        mask {
            RoundedRectangle(cornerRadius: space.length(43))
                .frame(width: space.length(Board.playRight - Board.playLeft),
                       height: space.length(Board.playBottom - Board.playTop))
                .position(space.point((Board.playLeft + Board.playRight) / 2,
                                      (Board.playTop + Board.playBottom) / 2))
        }
    }
}
