import SwiftUI

/// START と対戦画面の間に 2.5 秒だけ出す「対戦カード」。
/// 誰と誰が、どのルールで戦うかを見せて、心の準備をする間をつくる。
///
/// - 0.0 秒：MATCH UP。赤（プレイヤー1・CPU）の帯が名前を乗せて左から差し込む（青は 0.1 秒遅れて右から）
/// - 0.45 秒：中央に VS が叩きつけられる（白い光・輪・画面の揺れ）
/// - 0.7 秒：下からルールがせり上がる
/// - 2.1 秒：帯が左右へ飛び去り、VS がふくらんで消える。2.3 秒から暗くして、2.5 秒で対戦画面へ
///
/// 音（intro_sound）は 1 つのファイルに、帯の「シュッ」、VS の重低音、対戦画面までの駆け上がりをまとめてある
struct MatchIntroView: View {
    let player1: String
    let player2: String
    /// CPU 対戦のときの CPU の強さ。nil なら 2 人対戦
    let cpu: CPUDifficulty?
    let rules: MatchRules
    let onFinish: () -> Void

    @State private var startDate = Date()

    /// この画面を出しておく時間
    static let length = 2.5
    private static let vsTime = 0.45
    private static let ruleTime = 0.7
    private static let exitTime = 2.1
    private static let darkenTime = 2.3

    // 配置（900 x 1300 の座標）
    private static let redBand: ClosedRange<CGFloat> = 300...560
    private static let blueBand: ClosedRange<CGFloat> = 740...1000
    private static let center = CGPoint(x: 450, y: 650)
    private static let ruleY: CGFloat = 1150

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: Board.size)
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSince(startDate)
                let shake = shakeOffset(t)
                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ArenaBackground()
                        content(space, t: t)
                    }
                    .offset(x: space.length(shake.width), y: space.length(shake.height))

                    // VS の瞬間の白い光と、最後の暗転
                    Color.white.opacity(0.35 * flash(t))
                    Color.black.opacity(Ease.clamp((t - Self.darkenTime) / (Self.length - Self.darkenTime)))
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

            side(space, t: t, isPlayer1: true, exit: exit)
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
        let slideT = Ease.clamp((t - (isPlayer1 ? 0 : 0.1)) / 0.3)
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

            // 2.4 倍から叩きつけるように縮んで止まり、退場ではふくらんで消える
            let k = Ease.clamp(local / 0.22)
            VersusBadge(space: space, diameter: 192)
                .scaleEffect((2.4 - 1.4 * Ease.outBack(k)) * (1 + 0.8 * exit))
                .opacity(Ease.clamp(local / 0.04) * (1 - out))
                .position(space.point(Self.center.x, Self.center.y))
        }
    }

    // MARK: - 揺れと光

    /// VS の直後 0.27 秒だけ画面を揺らす（盤面座標）
    private func shakeOffset(_ t: Double) -> CGSize {
        let local = t - Self.vsTime
        guard local > 0 && local < 0.27 else { return .zero }
        let amount = (1 - local / 0.27) * 12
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
