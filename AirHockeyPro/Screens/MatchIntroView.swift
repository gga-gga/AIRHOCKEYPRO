import SwiftUI

/// 対戦画面の前に 3.4 秒だけ出す「対戦カード」。
/// 誰と誰が、どのルールで戦うかを見せて、心の準備をする間をつくる。
/// CPU 対戦では HOME の START のすぐあと、2 人対戦では準備画面（ReadyView）のあとに出す。
///
/// CPU 対戦（人は下の 1 人なので、縦に持った向き）：
///
/// それぞれの帯は、差し込む前に、入ってくる画面の端がその帯の色でちらつきながら強く光っていく（次が来る合図）。
///
/// - 0.0 秒：MATCH UP。0.05 秒から左の端が赤く光っていく
/// - 0.35 秒：赤（プレイヤー1・CPU）の帯が名前を乗せて左から差し込み、止まって見える瞬間（0.18 秒後）に小さく揺れる
/// - 0.75 秒：間をおいて焦らす。右の端が青く光っていく
/// - 1.05 秒：青（プレイヤー2）の帯が右から叩きつけるように差し込み、同じように小さく揺れる
/// - 1.55 秒：中央に VS が叩きつけられる（重低音の「ドゥン」・白い光・輪・大きな揺れ）
/// - 1.8 秒：下からルールがせり上がる
/// - 2.75 秒：VS がこちらへ迫ってきて、どんどん速く大きくなる（2.95 秒から帯は左右へ飛び去り、MATCH UP とルールは消える）。
///   黒い縁の輪が画面の外へ抜け、白い面が画面を埋めたところ（3.4 秒）で対戦画面へ。対戦画面は白からほどける
///
/// 2 人対戦（タブレットは 2 人の間に置いてあり、上下の端に 1 人ずつ座る）：
/// 両方の人にとって正面になるよう、自分の帯（名前）は自分の側に自分の向きで出す（上の人のぶんは逆さ）。
/// 共通の MATCH UP・VS・ルールは真ん中に、対戦中の文字と同じ横向きで出す。時間の流れは CPU 対戦と同じ
///
/// 音（intro_sound）は 1 つのファイルに、帯ごとの「シュッ」（差し込み始めがいちばん強い）、
/// VS の「ドゥン」、対戦画面までの駆け上がりを、この時間に合わせてまとめてある
/// （Tools/make_sounds.py の intro()。時間を変えたら音も作り直す）
struct MatchIntroView: View {
    let player1: String
    let player2: String
    /// CPU 対戦のときの CPU の強さ。nil なら 2 人対戦
    let cpu: CPUDifficulty?
    let rules: MatchRules
    let onFinish: () -> Void

    @State private var startDate = Date()

    /// この画面を出しておく時間
    static let length = 3.4
    /// 帯が差し込む長さと、差し込み始めてから止まって見えるまで（ここで小さく揺らす）
    private static let slideLength = 0.3
    private static let landDelay = 0.18
    /// 帯が来る前の合図（端の光）を始める時刻と、帯が差し込み始める時刻
    private static let redCueTime = 0.05
    private static let redTime = 0.35
    private static let blueCueTime = 0.75
    private static let blueTime = 1.05
    private static let vsTime = 1.55
    private static let ruleTime = 1.8
    /// VS が迫ってくるのを始める時刻と、帯が飛び去るのを始める時刻
    private static let zoomTime = 2.75
    private static let exitTime = 2.95

    // 配置（900 x 1300 の座標）
    private static let redBand: ClosedRange<CGFloat> = 300...560
    private static let blueBand: ClosedRange<CGFloat> = 740...1000
    private static let center = CGPoint(x: 450, y: 650)
    private static let ruleY: CGFloat = 1150
    /// 2 人対戦：自分の帯（下の人の向きで描き、上の人のぶんは 180° 回す）
    private static let ownBand: ClosedRange<CGFloat> = 960...1220
    /// 2 人対戦：真ん中の横向きの部分の大きさ（横向きの座標）
    private static let sharedSize = CGSize(width: 640, height: 560)

    private var isTwoPlayer: Bool { cpu == nil }

    /// 背景（暗い地と斜めの帯）にかける黒の濃さ
    private static let backgroundDim: Double = 0.6

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: Board.size)
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSince(startDate)
                let shake = shakeOffset(t)
                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ArenaBackground()
                        // 背景は暗く沈め、帯・VS・ルールに目が行くようにする
                        Color.black.opacity(Self.backgroundDim)
                        if isTwoPlayer {
                            twoPlayerContent(space, t: t)
                        } else {
                            content(space, t: t)
                        }
                    }
                    .offset(x: space.length(shake.width), y: space.length(shake.height))

                    // VS の瞬間の白い光と、最後に白で埋めきる 0.1 秒（迫ってきた VS の白い面のあと、画面の四隅まで）
                    Color.white.opacity(0.35 * flash(t))
                    Color.white.opacity(Ease.clamp((t - (Self.length - 0.12)) / 0.1))
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player1) 対 \(player2)")
        .onAppear {
            startDate = Date()
            BGMPlayer.shared.stop(fade: 0.2)   // 対戦カードは効果音だけ
            SoundPlayer.shared.play(.intro)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.length) { onFinish() }
        }
    }

    private func content(_ space: BoardSpace, t: Double) -> some View {
        let out = Ease.clamp((t - Self.exitTime) / 0.3)
        let exit = Ease.inCubic(out)

        return ZStack(alignment: .topLeading) {
            ScreenTitle(text: "MATCH UP", space: space)
                .opacity(Ease.clamp(t / 0.2) * (1 - out))
                .position(space.point(450, 170))

            edgeCue(space, t: t, band: Self.redBand, isPlayer1: true)
            side(space, t: t, isPlayer1: true, exit: exit)
            edgeCue(space, t: t, band: Self.blueBand, isPlayer1: false)
            side(space, t: t, isPlayer1: false, exit: exit)

            versus(space, t: t, out: out, exit: exit)

            let ruleT = Ease.clamp((t - Self.ruleTime) / 0.25)
            RuleStrip(rules: rules, space: space)
                .opacity(ruleT * (1 - out))
                .offset(y: space.length(30 * (1 - Ease.outCubic(ruleT))))
                .position(space.point(450, Self.ruleY))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    // MARK: - 帯（名前）

    private func side(_ space: BoardSpace, t: Double, isPlayer1: Bool, exit: Double) -> some View {
        let band = isPlayer1 ? Self.redBand : Self.blueBand
        let fromLeft = isPlayer1
        let direction: CGFloat = fromLeft ? -1 : 1
        let slideT = Ease.clamp((t - (isPlayer1 ? Self.redTime : Self.blueTime)) / Self.slideLength)
        let offset = direction * (950 * (1 - Ease.outCubic(slideT)) + 1000 * exit)
        let midY = (band.lowerBound + band.upperBound) / 2
        let label = isPlayer1 ? (cpu != nil ? "CPU" : "PLAYER 1") : "PLAYER 2"

        return ZStack(alignment: .topLeading) {
            SlantedBand(top: band.lowerBound, bottom: band.upperBound, fromLeft: fromLeft,
                        color: isPlayer1 ? Palette.redDark : Palette.blueDark, space: space) {
                BandWatermark(text: isPlayer1 ? "1P" : "2P", size: 380, space: space)
                    .position(space.point(fromLeft ? 700 : 200, midY))
            }

            CenteredText(text: label, font: AppFont.teko(size: space.length(34), weight: 600), color: .white)
                .fixedSize()
                .frame(width: space.length(400), alignment: fromLeft ? .leading : .trailing)
                .position(space.point(fromLeft ? 80 + 200 : 820 - 200, band.lowerBound + 45))

            NamePlate(name: isPlayer1 ? player1 : player2,
                      stripe: isPlayer1 ? Palette.redLight : Palette.blueLight,
                      size: CGSize(width: 640, height: 112), space: space)
                .position(space.point(fromLeft ? 380 : 520, midY + 28))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .offset(x: space.length(offset))
    }

    // MARK: - VS

    @ViewBuilder
    private func versus(_ space: BoardSpace, t: Double, out: Double, exit: Double) -> some View {
        if t >= Self.vsTime {
            let local = t - Self.vsTime

            // 広がる輪
            let wave = Ease.clamp(local / 0.5)
            if wave < 1 {
                let r = 70 + 330 * Ease.outCubic(wave)
                Circle()
                    .stroke(.white, lineWidth: space.length(22 * (1 - wave)))
                    .frame(width: space.length(r * 2), height: space.length(r * 2))
                    .opacity(1 - wave)
                    .position(space.point(Self.center.x, Self.center.y))
            }

            // 2.4 倍から叩きつけるように縮んで止まり、最後はこちらへ迫ってきて画面を埋める
            let k = Ease.clamp(local / 0.22)
            VersusBadge(space: space, diameter: 192, letterOpacity: Self.letterOpacity(t))
                .scaleEffect((2.4 - 1.4 * Ease.outBack(k)) * Self.zoom(t))
                .opacity(Ease.clamp(local / 0.04))
                .position(space.point(Self.center.x, Self.center.y))
        }
    }

    // MARK: - 2 人対戦

    private func twoPlayerContent(_ space: BoardSpace, t: Double) -> some View {
        let out = Ease.clamp((t - Self.exitTime) / 0.3)
        let exit = Ease.inCubic(out)

        return ZStack(alignment: .topLeading) {
            // 上の人（赤）のぶんは画面の中心で 180° 回す。端の光はそれぞれの人から見て帯が入ってくる右の端
            ZStack(alignment: .topLeading) {
                edgeCue(space, t: t, band: Self.ownBand, isPlayer1: true, fromLeft: false)
                ownSide(space, t: t, isPlayer1: true, exit: exit)
            }
            .rotationEffect(.degrees(180))
            edgeCue(space, t: t, band: Self.ownBand, isPlayer1: false)
            ownSide(space, t: t, isPlayer1: false, exit: exit)

            sharedCenter(space, t: t, out: out, exit: exit)
                .rotationEffect(.degrees(-90))
                .position(space.point(Self.center.x, Self.center.y))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    /// 自分の帯。下の端に座る人から見た向きで、右から差し込む（赤は redTime、青は間をおいて blueTime）
    private func ownSide(_ space: BoardSpace, t: Double, isPlayer1: Bool, exit: Double) -> some View {
        let band = Self.ownBand
        let slideT = Ease.clamp((t - (isPlayer1 ? Self.redTime : Self.blueTime)) / Self.slideLength)
        let offset = 950 * (1 - Ease.outCubic(slideT)) + 1000 * exit
        let midY = (band.lowerBound + band.upperBound) / 2

        return ZStack(alignment: .topLeading) {
            SlantedBand(top: band.lowerBound, bottom: band.upperBound, fromLeft: false,
                        color: isPlayer1 ? Palette.redDark : Palette.blueDark, space: space) {
                BandWatermark(text: isPlayer1 ? "1P" : "2P", size: 380, space: space)
                    .position(space.point(200, midY))
            }

            CenteredText(text: isPlayer1 ? "PLAYER 1" : "PLAYER 2",
                         font: AppFont.teko(size: space.length(34), weight: 600), color: .white)
                .fixedSize()
                .frame(width: space.length(400), alignment: .trailing)
                .position(space.point(820 - 200, band.lowerBound + 45))

            NamePlate(name: isPlayer1 ? player1 : player2,
                      stripe: isPlayer1 ? Palette.redLight : Palette.blueLight,
                      size: CGSize(width: 640, height: 112), space: space)
                .position(space.point(520, midY + 28))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .offset(x: space.length(offset))
    }

    /// 真ん中の共通部分（横向きの座標。中心が原点）：上に MATCH UP、中央に VS、下にルール
    private func sharedCenter(_ space: BoardSpace, t: Double, out: Double, exit: Double) -> some View {
        let local = t - Self.vsTime
        let wave = Ease.clamp(local / 0.5)
        let k = Ease.clamp(local / 0.22)
        let ruleT = Ease.clamp((t - Self.ruleTime) / 0.25)
        let vsY: CGFloat = -10

        return ZStack {
            ScreenTitle(text: "MATCH UP", space: space)
                .opacity(Ease.clamp(t / 0.2) * (1 - out))
                .offset(y: space.length(-205))

            if local >= 0 {
                if wave < 1 {
                    let r = 70 + 330 * Ease.outCubic(wave)
                    Circle()
                        .stroke(.white, lineWidth: space.length(22 * (1 - wave)))
                        .frame(width: space.length(r * 2), height: space.length(r * 2))
                        .opacity(1 - wave)
                        .offset(y: space.length(vsY))
                }
                VersusBadge(space: space, diameter: 192, letterOpacity: Self.letterOpacity(t))
                    .scaleEffect((2.4 - 1.4 * Ease.outBack(k)) * Self.zoom(t))
                    .opacity(Ease.clamp(local / 0.04))
                    .offset(y: space.length(vsY))
            }

            RuleStrip(rules: rules, space: space)
                .opacity(ruleT * (1 - out))
                .offset(y: space.length(190 + 30 * (1 - Ease.outCubic(ruleT))))
        }
        .frame(width: space.length(Self.sharedSize.width), height: space.length(Self.sharedSize.height))
    }

    // MARK: - VS が迫ってくる

    /// 最後に VS がこちらへ迫ってくるときの倍率。近づく速さは一定なので、見かけの大きさは 1 / 距離 で
    /// どんどん速くふくらみ、3.4 秒で 12.5 倍（白い面が画面を埋める）
    private static func zoom(_ t: Double) -> CGFloat {
        let p = Ease.clamp((t - zoomTime) / (length - zoomTime))
        return CGFloat(1 / (1 - 0.92 * pow(p, 1.5)))
    }

    /// 大きくなった VS の文字は薄くして、白い面だけが画面を埋めるようにする
    private static func letterOpacity(_ t: Double) -> Double {
        1 - Ease.clamp((Double(zoom(t)) - 2.5) / 3)
    }

    // MARK: - 揺れと光

    /// 帯が来る前の合図：その帯が差し込む画面の端に、帯の色の光がちらつきながら強まり、帯が来ると消える。
    /// fromLeft なら左の端（CPU 対戦の赤）、そうでなければ右の端
    private func edgeCue(_ space: BoardSpace, t: Double, band: ClosedRange<CGFloat>, isPlayer1: Bool,
                         fromLeft: Bool? = nil) -> some View {
        let left = fromLeft ?? (isPlayer1 && !isTwoPlayer)
        let cue = isPlayer1 ? Self.redCueTime : Self.blueCueTime
        let arrive = isPlayer1 ? Self.redTime : Self.blueTime
        let color = isPlayer1 ? Palette.redLight : Palette.blueLight
        let rise = Ease.clamp((t - cue) / (arrive - cue))
        let strength = rise * (1 - Ease.clamp((t - arrive) / 0.12)) * (0.7 + 0.3 * sin(t * 38))
        let height = band.upperBound - band.lowerBound
        let width: CGFloat = 248

        return ZStack(alignment: left ? .leading : .trailing) {
            LinearGradient(colors: [color.opacity(0), color.opacity(0.85 * strength)],
                           startPoint: left ? .trailing : .leading, endPoint: left ? .leading : .trailing)
            Color.white.opacity(0.9 * strength)
                .frame(width: space.length(8), height: space.length(height - 40))
        }
        .frame(width: space.length(width), height: space.length(height))
        .position(x: left ? space.length(width / 2) : space.container.width - space.length(width / 2),
                  y: space.point(0, (band.lowerBound + band.upperBound) / 2).y)
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    /// 帯が止まって見える瞬間に 0.15 秒だけ小さく、VS の直後 0.27 秒だけ大きく画面を揺らす（盤面座標）
    private func shakeOffset(_ t: Double) -> CGSize {
        let amount: Double
        let vs = t - Self.vsTime
        if vs > 0 && vs < 0.27 {
            amount = (1 - vs / 0.27) * 12
        } else if let land = [Self.redTime, Self.blueTime].map({ t - $0 - Self.landDelay }).first(where: { $0 > 0 && $0 < 0.15 }) {
            amount = (1 - land / 0.15) * 6
        } else {
            return .zero
        }
        return CGSize(width: sin(t * 95) * amount, height: cos(t * 71) * amount)
    }

    private func flash(_ t: Double) -> Double {
        guard t >= Self.vsTime else { return 0 }
        return Ease.clamp(1 - (t - Self.vsTime) / 0.15)
    }
}

/// 対戦カードの下に出すルール（黒いカプセルに、7 セグの値と見出し）
private struct RuleStrip: View {
    let rules: MatchRules
    let space: BoardSpace

    var body: some View {
        let headline: String = {
            if rules.timeLimit != nil { return "BEAT THE CLOCK" }
            let first = "FIRST TO \(rules.targetScore ?? 0)"
            return rules.deuce ? first + " / DEUCE" : first
        }()
        ZStack {
            Capsule().fill(.black)
                .shadow(color: .black.opacity(0.55), radius: space.length(9), y: space.length(6))
            Capsule().fill(Color(hex: 0x262626)).padding(space.length(10))
            HStack(spacing: space.length(24)) {
                ZStack {
                    Capsule().fill(Color(hex: 0x0E0E0E))
                    SevenSegmentText(text: rules.length.clockText, height: 52, space: space)
                }
                .frame(width: space.length(200), height: space.length(76))
                CenteredText(text: headline, font: AppFont.teko(size: space.length(56), weight: 700), color: .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: space.length(330))
            }
        }
        .frame(width: space.length(600), height: space.length(120))
    }
}
