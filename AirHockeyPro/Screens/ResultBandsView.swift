import SwiftUI

/// 結果画面の中身。2 人対戦と CPU 対戦で並びは違うが、帯・WIN / LOSE・得点の札・丸い HOME の作りと動きは同じ。
///
/// 2 人対戦：タブレットを 2 人の間に置いたまま見るので、上下の端に座る 2 人それぞれに正面を向ける。
/// - 自分の帯（下の端の人から見た向き。上の人＝赤のぶんは画面の中心で 180° 回す）：
///   左の列に WIN / LOSE と一言、右の列に名前と得点（自分の得点を大きく左、相手の得点は小さな灰色の札）。
///   得点も自分の向きで「自分 − 相手」なので、横向きの文字はない
/// - 勝った人：帯に紙吹雪とときどき横切る光、WIN が弾け、自分の得点が 0 から数え上がって光る
/// - 負けた人：帯が暗く沈み、LOSE が 1 文字ずつ落ちて少し傾き、自分の得点が少しうなだれる
/// - 真ん中（2 人で共有するもの）：2 人に向けた GAME SET が重なって出て分かれ → 光がひと回りして
///   センターサークルを描き → その中に向きのない丸い HOME（家の絵）
/// - 一言は点差で変わる（mood）
///
/// CPU 対戦（cpuContent）：見る人は 1 人なので、全部を縦に持った向きで、上から
/// GAME SET → CPU（赤）の帯 → 得点 → 人（青）の帯 → HOME（手前）。
/// 勝った側は大きな帯（大きな WIN、その下に幅の広い名前の欄）、負けた側は細く暗い帯（LOSE と名前）。
/// 得点は黒いカプセルに赤と青を埋め込んだもの（ScorePair）。紙吹雪・横切る光・一言は人の帯だけ
struct ResultBandsView: View {
    let result: MatchResult
    let onBack: () -> Void

    @State private var startDate = Date()
    /// 動きがすべて止まったか（止まったら描くのをやめて電池を節約する）
    @State private var isSettled = false

    private var player1Won: Bool { result.score1 > result.score2 }
    private var isCPUMatch: Bool { !result.isTwoPlayer }

    /// WIN が飛び出す時刻（帯が差し込み始めてから）
    static let winPopTime = 0.25
    /// 得点が出る時刻
    static let scorePopTime = 0.45
    /// HOME が出る時刻
    private static let homeTime = 0.95
    /// 紙吹雪・横切る光・HOME の波紋を止める時刻（紙吹雪は 0.6 秒で消える）
    static let calmTime = 5.0
    /// 描くのをやめる時刻（そのあとはこの時刻の 1 枚のまま）
    private static let settleTime = 6.0
    /// GAME SET の文字の大きさ（2 人対戦・CPU 対戦で同じ）
    private static let gameSetSize: CGFloat = 84

    /// 帯の上下（盤面座標。下の人の向き）
    private static let band: ClosedRange<CGFloat> = 960...1220
    /// 左の列（WIN / LOSE と一言）の中心
    private static let leftColumnX: CGFloat = 210
    /// WIN / LOSE と一言の高さ
    private static let bigWordY: CGFloat = 1066
    private static let moodY: CGFloat = 1180
    /// 名前の欄と得点の列
    private static let nameCenter = CGPoint(x: 620, y: 1032)
    private static let nameSize = CGSize(width: 400, height: 72)
    private static let scoreY: CGFloat = 1146
    private static let ownScoreX: CGFloat = 525
    private static let otherScoreX: CGFloat = 740
    /// 自分の得点の札（外形）
    private static let ownScoreSize = CGSize(width: 184, height: 96)
    /// 真ん中
    private static let center = CGPoint(x: 450, y: 650)
    private static let circleRadius: CGFloat = 118
    private static let homeDiameter: CGFloat = 180

    var body: some View {
        ArenaScreen { space in
            // 紙吹雪や光は 5 秒まで動き、6 秒で止める
            TimelineView(.animation(paused: isSettled)) { timeline in
                let t = isSettled ? Self.settleTime : timeline.date.timeIntervalSince(startDate)
                if isCPUMatch {
                    cpuContent(space, t: t)
                } else {
                    content(space, t: t)
                }
            }
        }
        .onAppear {
            startDate = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleTime) { isSettled = true }
        }
    }

    private func content(_ space: BoardSpace, t: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.6)

            // 勝った人の帯から先に差し込む
            ownSide(space, t: t - (player1Won ? 0 : 0.15), isPlayer1: true)
                .rotationEffect(.degrees(180))
            ownSide(space, t: t - (player1Won ? 0.15 : 0), isPlayer1: false)

            sharedCenter(space, t: t)

            // 出てくるときの暗転明け
            Color.black.opacity(1 - Ease.clamp(t / 0.2))
                .allowsHitTesting(false)
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    // MARK: - 自分の帯

    /// 下の端に座る人から見た向きで描く。t はこの帯が差し込み始めてからの時間
    private func ownSide(_ space: BoardSpace, t: Double, isPlayer1: Bool) -> some View {
        let won = isPlayer1 == player1Won
        let color = isPlayer1 ? Palette.redDark : Palette.blueDark
        let light = isPlayer1 ? Palette.redLight : Palette.blueLight
        let mine = isPlayer1 ? result.score1 : result.score2
        let theirs = isPlayer1 ? result.score2 : result.score1
        let name = isPlayer1 ? result.player1 : result.player2
        let slide = 950 * (1 - Ease.outCubic(Ease.clamp(t / 0.3)))
        // 負けた側は帯が少し沈む
        let sink = won ? 0 : 6 * Ease.outCubic(Ease.clamp((t - 0.9) / 0.5))
        let band = Self.band

        return ZStack(alignment: .topLeading) {
            SlantedBand(top: band.lowerBound, bottom: band.upperBound, fromLeft: false,
                        color: color, dimmed: !won, space: space) {
                BandWatermark(text: isPlayer1 ? "1P" : "2P", size: 380, space: space)
                    .position(space.point(190, 1090))
                if won {
                    WinnerBandEffects(t: t, light: light, burstCenter: CGPoint(x: Self.leftColumnX, y: Self.bigWordY),
                                      band: band, cheer: true, space: space)
                } else {
                    // 帯がゆっくり暗くなる
                    Color.black.opacity(0.25 * Ease.clamp((t - 0.8) / 0.8))
                }
            }

            if won {
                winWord(space, t: t)
            } else {
                loseWord(space, t: t)
            }

            moodLine(space, t: t, won: won, mine: mine, theirs: theirs)

            NamePlate(name: name, stripe: light, size: Self.nameSize, space: space, fontSize: 42)
                .overlay {
                    if !won {
                        RoundedRectangle(cornerRadius: space.length(9)).fill(.black.opacity(0.35))
                    }
                }
                .position(space.point(Self.nameCenter.x, Self.nameCenter.y))

            scores(space, t: t, won: won, mine: mine, theirs: theirs, color: color, light: light,
                   dimColor: isPlayer1 ? Color(hex: 0x560000) : Color(hex: 0x092B3B))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .offset(x: space.length(slide), y: space.length(sink))
        .opacity(t > 0 ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(won ? "勝ち" : "負け") \(mine) 対 \(theirs)")
    }

    /// WIN：少し大きく弾けて出て止まる（帯からはみ出さないよう 1.35 倍から）
    private func winWord(_ space: BoardSpace, t: Double, at point: CGPoint? = nil, size: CGFloat = 140) -> some View {
        let k = Ease.clamp((t - Self.winPopTime) / 0.26)
        let point = point ?? CGPoint(x: Self.leftColumnX, y: Self.bigWordY)
        return CenteredText(text: "WIN", font: AppFont.teko(size: space.length(size), weight: 700), color: .white)
            .fixedSize()
            .shadow(color: .black.opacity(0.45), radius: space.length(6), x: space.length(5), y: space.length(5))
            .scaleEffect(1.35 - 0.35 * Ease.outBack(k))
            .opacity(Ease.clamp((t - Self.winPopTime) / 0.06))
            .position(space.point(point.x, point.y))
    }

    /// LOSE：1 文字ずつ上から落ちてきて、止まったあと少し傾く
    private func loseWord(_ space: BoardSpace, t: Double, at point: CGPoint? = nil, size: CGFloat = 104) -> some View {
        let letters = Array("LOSE")
        let point = point ?? CGPoint(x: Self.leftColumnX, y: Self.bigWordY)
        let lean = Ease.outCubic(Ease.clamp((t - 1.0) / 0.4))
        return HStack(spacing: space.length(4)) {
            ForEach(letters.indices, id: \.self) { i in
                let k = Ease.clamp((t - 0.45 - Double(i) * 0.07) / 0.32)
                let drop = (1 - k) * (1 - k) * 70
                let tilt = -0.07 * lean * (Double(i) - 1.5) / 1.5
                CenteredText(text: String(letters[i]), font: AppFont.teko(size: space.length(size), weight: 600),
                             color: .white)
                    .fixedSize()
                    .rotationEffect(.radians(tilt))
                    .offset(y: space.length(-drop + abs(tilt) * 30))
                    .opacity(0.62 * Ease.clamp(k * 3))
            }
        }
        .fixedSize()
        .position(space.point(point.x, point.y))
    }

    /// WIN / LOSE の下の一言（勝った側は金色で大きめ）
    private func moodLine(_ space: BoardSpace, t: Double, won: Bool, mine: Int, theirs: Int,
                          at point: CGPoint? = nil, size: CGFloat? = nil) -> some View {
        let k = Ease.clamp((t - (won ? 0.75 : 1.05)) / 0.3)
        let point = point ?? CGPoint(x: Self.leftColumnX, y: Self.moodY)
        return Text(Self.mood(won: won, mine: mine, theirs: theirs))
            .font(Font(AppFont.japanese(size: space.length(size ?? (won ? 34 : 28))) as CTFont))
            .foregroundStyle(won ? Color(hex: 0xFFD966) : .white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: space.length(300))
            .opacity(k * (won ? 1 : 0.8))
            .offset(y: space.length(10 * (1 - Ease.outCubic(k))))
            .position(space.point(point.x, point.y))
    }

    /// 点差で変わる一言
    static func mood(won: Bool, mine: Int, theirs: Int) -> String {
        let gap = abs(mine - theirs)
        if won {
            if theirs == 0 { return "完封勝利！" }
            if gap >= 5 { return "圧勝！" }
            if gap == 1 { return "接戦を制した！" }
            return "勝利！"
        }
        return gap <= 2 ? "おしい！ \(gap) 点差" : "ドンマイ！ 次は勝とう"
    }

    /// 得点：自分の得点を大きく（左）、相手の得点は勝ち負けどちらでも小さな灰色の札（わき役）。
    /// dimColor は負けた側の自分の札の色（チームの色を 55% 暗くしたもの）
    private func scores(_ space: BoardSpace, t: Double, won: Bool, mine: Int, theirs: Int,
                        color: Color, light: Color, dimColor: Color) -> some View {
        let popT = Ease.clamp((t - Self.scorePopTime) / 0.3)
        let size = Self.ownScoreSize
        // 勝った側は 0 から数え上がる。負けた側はすぐに出て、あとで少しうなだれる
        let shown = won ? Int((Double(mine) * Ease.outCubic(Ease.clamp((t - Self.scorePopTime) / 0.55))).rounded()) : mine
        let droop = won ? 0 : Ease.outCubic(Ease.clamp((t - 0.95) / 0.45))
        let glow = 0.5 + 0.5 * sin(max(0, t - 1.1) * 4)
        let burst = Ease.clamp((t - 1.0) / 0.5)

        return ZStack(alignment: .topLeading) {
            // 相手
            Capsule().fill(Color(hex: 0x3A3A3A))
                .overlay(SevenSegmentNumber(value: theirs, space: space, upright: true, height: 36,
                                            color: Color(hex: 0x9A9A9A)))
                .padding(space.length(5))
                .background(Capsule().fill(.black))
                .frame(width: space.length(112), height: space.length(60))
                .position(space.point(Self.otherScoreX, Self.scoreY))

            Capsule().fill(.white.opacity(0.7))
                .frame(width: space.length(22), height: space.length(8))
                .position(space.point(651, Self.scoreY))

            // 自分
            Capsule().fill(won ? color : dimColor)
                .overlay {
                    if won { Capsule().stroke(.white, lineWidth: space.length(4)) }
                }
                .overlay(SevenSegmentNumber(value: shown, space: space, upright: true, height: 62,
                                            color: won ? .white : .white.opacity(0.6)))
                .padding(space.length(6))
                .background(Capsule().fill(.black)
                    .shadow(color: won && t > 1.0 ? light : .clear, radius: space.length((18 + 14 * glow) / 2)))
                .frame(width: space.length(size.width), height: space.length(size.height))
                .scaleEffect(won ? 0.6 + 0.4 * Ease.outBack(popT) : 1)
                .rotationEffect(.radians(0.07 * droop), anchor: .bottomLeading)
                .offset(y: space.length(8 * droop))
                .position(space.point(Self.ownScoreX, Self.scoreY))

            // 勝った側：数え終わったところで札から光の枠が広がる
            if won && burst > 0 && burst < 1 {
                let grow = Ease.outCubic(burst)
                Capsule().stroke(.white, lineWidth: space.length(6 * (1 - burst)))
                    .frame(width: space.length(size.width + 60 * grow), height: space.length(size.height + 40 * grow))
                    .opacity(1 - burst)
                    .position(space.point(Self.ownScoreX, Self.scoreY))
            }
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .opacity(Ease.clamp((t - Self.scorePopTime) / 0.1))
    }

    // MARK: - 真ん中

    private func sharedCenter(_ space: BoardSpace, t: Double) -> some View {
        let c = Self.center
        // GAME SET：真ん中で重なって出て、2 人の方へ分かれていく
        let split = Ease.outCubic(Ease.clamp((t - 0.15) / 0.45))
        let distance = 30 + 150 * split
        let titleOpacity = Ease.clamp((t - 0.15) / 0.12) * 0.95
        // 光がひと回りしてセンターサークルを描く
        let draw = Ease.inOutCubic(Ease.clamp((t - 0.45) / 0.5))
        let homeT = Ease.clamp((t - Self.homeTime) / 0.32)

        return ZStack(alignment: .topLeading) {
            // 下の人に向けたものと、上の人に向けた（逆さの）もの
            ForEach([false, true], id: \.self) { flipped in
                CenteredText(text: "GAME SET", font: AppFont.teko(size: space.length(Self.gameSetSize), weight: 700),
                             color: .white)
                    .fixedSize()
                    .shadow(color: .black.opacity(0.6), radius: space.length(5))
                    .rotationEffect(.degrees(flipped ? 180 : 0))
                    .opacity(titleOpacity)
                    .position(space.point(c.x, c.y + (flipped ? -distance : distance)))
            }

            if draw > 0 {
                CenterCircleStroke(progress: draw)
                    .stroke(.white.opacity(0.45), style: StrokeStyle(lineWidth: space.length(6), lineCap: .butt))
                    .frame(width: space.length(Self.circleRadius * 2), height: space.length(Self.circleRadius * 2))
                    .position(space.point(c.x, c.y))
                if draw < 1 {
                    // 描いている先の光
                    let angle = -Double.pi / 2 + 2 * Double.pi * draw
                    let head = CGPoint(x: c.x + Self.circleRadius * cos(angle), y: c.y + Self.circleRadius * sin(angle))
                    Circle()
                        .fill(RadialGradient(colors: [.white.opacity(0.95), .white.opacity(0)], center: .center,
                                             startRadius: 0, endRadius: space.length(26)))
                        .frame(width: space.length(52), height: space.length(52))
                        .position(space.point(head.x, head.y))
                }
            }

            if homeT > 0 {
                // 止まったら、ゆっくり波紋が広がる（5 秒まで）
                let pulseTime = t - 1.8
                if pulseTime > 0 && t < Self.calmTime {
                    let p = pulseTime.truncatingRemainder(dividingBy: 1.6) / 1.6
                    let r: CGFloat = Self.homeDiameter / 2 + 6 + 30 * CGFloat(p)
                    Circle().stroke(.white, lineWidth: space.length(4))
                        .frame(width: space.length(r * 2), height: space.length(r * 2))
                        .opacity(0.5 * (1 - p))
                        .position(space.point(c.x, c.y))
                }
                HomeDiscButton(color: player1Won ? Palette.redDark : Palette.blueDark,
                               diameter: Self.homeDiameter, space: space, action: onBack)
                    .scaleEffect(0.5 + 0.5 * Ease.outBack(homeT))
                    .opacity(Ease.clamp(homeT * 4))
                    .position(space.point(c.x, c.y))
            }
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }
}

// MARK: - CPU 対戦

extension ResultBandsView {
    /// CPU 対戦の並び（盤面座標）。帯は CPU（赤）が上、人（青）が下。勝った側の帯が大きく、負けた側の帯は細い
    fileprivate enum CPULayout {
        static let titleY: CGFloat = 105
        static let firstBandTop: CGFloat = 190
        static let bigBandHeight: CGFloat = 400
        static let thinBandHeight: CGFloat = 180
        /// 帯の端から得点の中心まで
        static let scoreGap: CGFloat = 115
        /// 大きな帯の上端から WIN・一言・名前の欄まで
        static let winRow: CGFloat = 140
        static let winMoodRow: CGFloat = 236
        static let winNameRow: CGFloat = 315
        static let homeY: CGFloat = 1178
        static let homeRingRadius: CGFloat = 96
        static let homeDiameter: CGFloat = 148
    }

    /// 上の帯（CPU）・得点・下の帯（人）の位置
    private var cpuRows: (red: ClosedRange<CGFloat>, score: CGFloat, blue: ClosedRange<CGFloat>) {
        let top = CPULayout.firstBandTop
        let redHeight = player1Won ? CPULayout.bigBandHeight : CPULayout.thinBandHeight
        let blueHeight = player1Won ? CPULayout.thinBandHeight : CPULayout.bigBandHeight
        let score = top + redHeight + CPULayout.scoreGap
        let blueTop = score + CPULayout.scoreGap
        return (top...(top + redHeight), score, blueTop...(blueTop + blueHeight))
    }

    fileprivate func cpuContent(_ space: BoardSpace, t: Double) -> some View {
        let titleT = Ease.clamp((t - 0.1) / 0.3)
        let rows = cpuRows
        let scoreT = Ease.clamp((t - Self.scorePopTime) / 0.3)
        return ZStack(alignment: .topLeading) {
            Color.black.opacity(0.6)

            CenteredText(text: "GAME SET", font: AppFont.teko(size: space.length(Self.gameSetSize), weight: 700),
                         color: .white)
                .fixedSize()
                .shadow(color: .black.opacity(0.6), radius: space.length(6))
                .opacity(titleT)
                .offset(y: space.length(-14 * (1 - Ease.outCubic(titleT))))
                .position(space.point(450, CPULayout.titleY))

            // 勝った側の大きな帯が先に、負けた側の細い帯は 0.55 秒から（CPU は左から、人は右から）
            if player1Won {
                cpuWinBand(space, t: t, isCPU: true, band: rows.red)
                cpuLoseBand(space, t: t - 0.55, isCPU: false, band: rows.blue)
            } else {
                cpuWinBand(space, t: t, isCPU: false, band: rows.blue)
                cpuLoseBand(space, t: t - 0.55, isCPU: true, band: rows.red)
            }

            // 得点：黒いカプセルに赤（CPU）と青（人）を埋め込んだもの。勝った側の札が明るく、負けた側はやや暗い
            ScorePair(score1: result.score1, score2: result.score2, space: space, t: t)
                .scaleEffect(1.15 * (0.6 + 0.4 * Ease.outBack(scoreT)))
                .opacity(Ease.clamp((t - Self.scorePopTime) / 0.12))
                .position(space.point(450, rows.score))

            cpuHome(space, t: t)

            Color.black.opacity(1 - Ease.clamp(t / 0.2))
                .allowsHitTesting(false)
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    /// 勝った側の大きな帯：大きな WIN（輪が広がる）→ その下に名前。
    /// 人が勝ったときは紙吹雪と横切る光、WIN と名前の間に一言
    private func cpuWinBand(_ space: BoardSpace, t: Double, isCPU: Bool, band: ClosedRange<CGFloat>) -> some View {
        let light = isCPU ? Palette.redLight : Palette.blueLight
        let name = isCPU ? result.player1 : result.player2
        let winCenter = CGPoint(x: 450, y: band.lowerBound + CPULayout.winRow)
        let slide = (isCPU ? -950 : 950) * (1 - Ease.outCubic(Ease.clamp(t / 0.3)))
        let winT = Ease.clamp((t - Self.winPopTime) / 0.26)
        let nameT = Ease.clamp((t - 0.4) / 0.3)

        return ZStack(alignment: .topLeading) {
            SlantedBand(top: band.lowerBound, bottom: band.upperBound, fromLeft: isCPU,
                        color: isCPU ? Palette.redDark : Palette.blueDark, space: space) {
                BandWatermark(text: isCPU ? "CPU" : "2P", size: 440, space: space)
                    .position(space.point(isCPU ? 720 : 180, band.lowerBound + 210))
                WinnerBandEffects(t: t, light: light, burstCenter: winCenter, band: band, cheer: !isCPU, space: space)
            }

            // 大きく飛び込んで少し縮んで止まる
            CenteredText(text: "WIN", font: AppFont.teko(size: space.length(220), weight: 700), color: .white)
                .fixedSize()
                .shadow(color: .black.opacity(0.45), radius: space.length(6), x: space.length(5), y: space.length(5))
                .scaleEffect(1.7 - 0.7 * Ease.outBack(winT))
                .opacity(Ease.clamp((t - Self.winPopTime) / 0.06))
                .position(space.point(winCenter.x, winCenter.y))

            if !isCPU {
                moodLine(space, t: t, won: true, mine: result.score2, theirs: result.score1,
                         at: CGPoint(x: 450, y: band.lowerBound + CPULayout.winMoodRow), size: 34)
            }

            NamePlate(name: name, stripe: light, size: CGSize(width: 640, height: 104), space: space)
                .opacity(nameT)
                .offset(y: space.length(16 * (1 - Ease.outCubic(nameT))))
                .position(space.point(450, band.lowerBound + CPULayout.winNameRow))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .offset(x: space.length(slide))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) 勝ち")
    }

    /// 負けた側の細く暗い帯：切り口の側に LOSE（1 文字ずつ落ちる）、反対側に名前。人が負けたときは名前の下に一言。
    /// t はこの帯が差し込み始めてからの時間
    private func cpuLoseBand(_ space: BoardSpace, t: Double, isCPU: Bool, band: ClosedRange<CGFloat>) -> some View {
        let name = isCPU ? result.player1 : result.player2
        let midY = (band.lowerBound + band.upperBound) / 2
        let nameX: CGFloat = isCPU ? 380 : 520
        let slide = (isCPU ? -950 : 950) * (1 - Ease.outCubic(Ease.clamp(t / 0.3)))

        return ZStack(alignment: .topLeading) {
            SlantedBand(top: band.lowerBound, bottom: band.upperBound, fromLeft: isCPU,
                        color: isCPU ? Palette.redDark : Palette.blueDark, dimmed: true, space: space) {
                EmptyView()
            }

            // loseWord は 0.45 秒から落ち始めるので、帯が入りきった頃（0.2 秒）に合わせる
            loseWord(space, t: t + 0.25, at: CGPoint(x: isCPU ? 770 : 130, y: midY), size: 76)

            NamePlate(name: name, stripe: isCPU ? Palette.redLight : Palette.blueLight,
                      size: CGSize(width: 540, height: 84), space: space)
                .overlay(RoundedRectangle(cornerRadius: space.length(10)).fill(.black.opacity(0.35)))
                .position(space.point(nameX, isCPU ? midY : midY - 22))

            if !isCPU {
                moodLine(space, t: t + 0.55, won: false, mine: result.score2, theirs: result.score1,
                         at: CGPoint(x: nameX, y: midY + 54), size: 26)
            }
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .offset(x: space.length(slide))
        .opacity(t > 0 ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) 負け")
    }

    /// HOME：手前（画面の下）に。光がひと回りして輪を描き、その中に丸い HOME（2 人対戦と同じ動き）
    private func cpuHome(_ space: BoardSpace, t: Double) -> some View {
        let c = CGPoint(x: 450, y: CPULayout.homeY)
        let radius = CPULayout.homeRingRadius
        let draw = Ease.inOutCubic(Ease.clamp((t - 0.6) / 0.5))
        let homeT = Ease.clamp((t - 1.0) / 0.32)

        return ZStack(alignment: .topLeading) {
            if draw > 0 {
                CenterCircleStroke(progress: draw)
                    .stroke(.white.opacity(0.45), style: StrokeStyle(lineWidth: space.length(6), lineCap: .butt))
                    .frame(width: space.length(radius * 2), height: space.length(radius * 2))
                    .position(space.point(c.x, c.y))
                if draw < 1 {
                    let angle = -Double.pi / 2 + 2 * Double.pi * draw
                    let head = CGPoint(x: c.x + radius * cos(angle), y: c.y + radius * sin(angle))
                    Circle()
                        .fill(RadialGradient(colors: [.white.opacity(0.95), .white.opacity(0)], center: .center,
                                             startRadius: 0, endRadius: space.length(24)))
                        .frame(width: space.length(48), height: space.length(48))
                        .position(space.point(head.x, head.y))
                }
            }

            if homeT > 0 {
                // 止まったら、ゆっくり波紋が広がる（5 秒まで）
                let pulseTime = t - 1.8
                if pulseTime > 0 && t < Self.calmTime {
                    let p = pulseTime.truncatingRemainder(dividingBy: 1.6) / 1.6
                    let r: CGFloat = CPULayout.homeDiameter / 2 + 6 + 30 * CGFloat(p)
                    Circle().stroke(.white, lineWidth: space.length(4))
                        .frame(width: space.length(r * 2), height: space.length(r * 2))
                        .opacity(0.5 * (1 - p))
                        .position(space.point(c.x, c.y))
                }
                HomeDiscButton(color: player1Won ? Palette.redDark : Palette.blueDark,
                               diameter: CPULayout.homeDiameter, space: space, action: onBack)
                    .scaleEffect(0.5 + 0.5 * Ease.outBack(homeT))
                    .opacity(Ease.clamp(homeT * 4))
                    .position(space.point(c.x, c.y))
            }
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }
}

// MARK: - 部品

/// 勝った側の帯の中の動き：紙吹雪（ずっと降る）、ときどき横切る光（この 2 つは cheer のときだけ）、WIN と同時に広がる輪。
/// 帯の中に置く（SlantedBand が帯の形で切り抜く）
private struct WinnerBandEffects: View {
    let t: Double
    let light: Color
    let burstCenter: CGPoint
    let band: ClosedRange<CGFloat>
    /// 紙吹雪と横切る光を出すか（false なら WIN と同時に広がる輪だけ。CPU が勝ったとき）
    let cheer: Bool
    let space: BoardSpace

    private static let pieceCount = 34

    var body: some View {
        Canvas { context, _ in
            let space = self.space
            let k = space.scale

            // 紙吹雪
            // 5 秒から 0.6 秒で消える
            let fade = Ease.clamp((t - 0.3) / 0.3) * (1 - Ease.clamp((t - ResultBandsView.calmTime) / 0.6))
            if cheer && fade > 0 {
                let colors: [Color] = [.white, light, Color(hex: 0xFFD966)]
                for i in 0..<Self.pieceCount {
                    let h1 = Self.hash(Double(i * 3 + 1)), h2 = Self.hash(Double(i * 3 + 2)), h3 = Self.hash(Double(i * 3 + 3))
                    let speed = 70 + 90 * h2
                    // 帯の高さぶん（と少し）を降りては上に戻る
                    let cycle = band.upperBound - band.lowerBound + 40
                    let y = band.lowerBound - 10 + (t * speed + h3 * cycle).truncatingRemainder(dividingBy: cycle)
                    let x = 40 + h1 * 900 + sin(t * 2 + Double(i)) * 14
                    var piece = context
                    piece.opacity = fade * (0.55 + 0.45 * h3)
                    piece.translateBy(x: space.point(x, y).x, y: space.point(x, y).y)
                    piece.rotate(by: .radians(t * 3 * (h2 - 0.5) * 4 + Double(i)))
                    piece.fill(Path(CGRect(x: -6 * k, y: -3 * k, width: 12 * k, height: 6 * k)),
                               with: .color(colors[i % 3]))
                }
            }

            // 1.2 秒からは 2.4 秒ごとに、斜めの光が帯を横切る
            if cheer && t > 1.2 && t < ResultBandsView.calmTime {
                let sweep = (t - 1.2).truncatingRemainder(dividingBy: 2.4) / 0.6
                if sweep < 1 {
                    let x = -200 + 1300 * sweep
                    let midY = (band.lowerBound + band.upperBound) / 2
                    var shine = context
                    let pivot = space.point(x, midY)
                    shine.translateBy(x: pivot.x, y: pivot.y)
                    shine.concatenate(CGAffineTransform(a: 1, b: 0, c: -ArenaBackground.slant, d: 1, tx: 0, ty: 0))
                    shine.translateBy(x: -pivot.x, y: -pivot.y)
                    let rect = CGRect(x: space.point(x - 120, 0).x, y: space.point(0, band.lowerBound).y,
                                      width: 240 * k, height: (band.upperBound - band.lowerBound) * k)
                    shine.fill(Path(rect), with: .linearGradient(
                        Gradient(colors: [.white.opacity(0), .white.opacity(0.28), .white.opacity(0)]),
                        startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
                }
            }

            // WIN と同時に広がる輪
            for i in 0..<2 {
                let w = Ease.clamp((t - 0.25 - Double(i) * 0.12) / 0.7)
                guard w > 0 && w < 1 else { continue }
                let r = (40 + 520 * Ease.outCubic(w)) * k
                let c = space.point(burstCenter.x, burstCenter.y)
                var ring = context
                ring.opacity = 1 - w
                ring.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                            with: .color(.white.opacity(0.6)), lineWidth: 18 * (1 - w) * k)
            }
        }
        .allowsHitTesting(false)
    }

    /// 0〜1 の決まった乱数
    private static func hash(_ n: Double) -> Double {
        let v = sin(n * 127.1) * 43758.5453
        return v - v.rounded(.down)
    }
}

/// センターサークル：真上から時計回りに progress（0〜1）だけ描いた円
private struct CenterCircleStroke: Shape {
    var progress: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                 startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * progress), clockwise: false)
        return p
    }
}

/// 丸い HOME ボタン（黒い縁の中を勝った側の色で塗り、白い家の絵。向きがないので上下どちらの人にも読める）
private struct HomeDiscButton: View {
    let color: Color
    let diameter: CGFloat
    let space: BoardSpace
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(.black)
                    .shadow(color: .black.opacity(0.5), radius: space.length(7))
                Circle().fill(color)
                    .overlay(Circle().stroke(.white, lineWidth: space.length(4)))
                    .padding(space.length(diameter * 0.045))
                HouseShape().fill(.white)
                    .frame(width: space.length(diameter * 0.43), height: space.length(diameter * 0.39))
            }
        }
        .buttonStyle(PressScaleButtonStyle())
        .frame(width: space.length(diameter), height: space.length(diameter))
        .contentShape(Circle())
        .accessibilityLabel("HOME")
    }
}

/// 家の絵（屋根と、戸口を抜いた壁）
private struct HouseShape: Shape {
    func path(in rect: CGRect) -> Path {
        // 56 x 50 の枠で描いた形を rect に合わせる
        let points: [(CGFloat, CGFloat)] = [(28, 0), (56, 24), (48, 24), (48, 50), (34, 50), (34, 34),
                                            (22, 34), (22, 50), (8, 50), (8, 24), (0, 24)]
        var p = Path()
        p.addLines(points.map { CGPoint(x: rect.minX + $0.0 / 56 * rect.width, y: rect.minY + $0.1 / 50 * rect.height) })
        p.closeSubpath()
        return p
    }
}
