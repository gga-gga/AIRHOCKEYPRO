import SwiftUI

/// タイトル画面。アプリを起動したときだけ出す（結果画面の HOME からは HOME 画面に戻る）。
///
/// - 0.0 秒：赤い帯が左から、青い帯が右から差し込む
/// - 0.45 秒：赤い帯の上に AIR HOCKEY が叩きつけられる（白い光・輪・画面の揺れ）
/// - 0.62 秒：青い帯の上に PRO の札がひねりながら飛び出す
/// - 0.9 秒から：後ろを光るパックが飛び交う（帯の裏もくぐる。軌跡は跳ね返った壁の側の色）
/// - 0.95 秒：PRO の札が収まったところで「AIR HOCKEY PRO」のナレーション（声は 1.3 秒。その間 BGM を小さくする）
/// - 1.2 秒から：TAP TO START が点滅。1.3 秒から 2.6 秒ごとに光の筋がロゴを横切る
/// - どこを押しても（登場の途中でも）、帯が飛び去りロゴがふくらんで消えて、初期画面へ
/// - 左下の「VER 1.0 ⓘ」の札だけは別：押すと詳細・クレジット（InfoPanel）が開く。開いているあいだは始めない
struct TitleView: View {
    let onStart: () -> Void

    @State private var startDate = Date()
    /// 押された時刻（startDate からの秒）。押されるまでは nil
    @State private var tapTime: Double?
    /// 詳細・クレジットを開いているか
    @State private var showsInfo = false

    private static let logoTime = 0.45
    private static let badgeTime = 0.62
    private static let rallyTime = 0.9
    /// ナレーションを鳴らし始める時刻と、BGM を小さくしておく長さ（声が終わるまで）。
    /// 音のファイルは頭に 0.1 秒の無音があるので、0.85 秒に鳴らすと 0.95 秒に声が出る
    private static let voiceTime = 0.85
    private static let voiceLength = 1.5
    private static let promptTime = 1.2
    private static let shineTime = 1.3
    private static let shineInterval = 2.6
    /// 押してから帯とロゴが飛び去るまで（BGM もこの間に消す）。HOME へは切り替えの帯（Curtain.swapTime）で替わる
    private static let exitLength = 0.35

    // 配置（900 x 1300 の座標）
    private static let redBand: ClosedRange<CGFloat> = 330...560
    private static let blueBand: ClosedRange<CGFloat> = 580...790
    private static let logoCenter = CGPoint(x: 450, y: 455)
    private static let badgeCenter = CGPoint(x: 450, y: 688)
    private static let promptY: CGFloat = 1172

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: Board.size)
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSince(startDate)
                let out = tapTime.map { Ease.clamp((t - $0) / Self.exitLength) } ?? 0
                let shake = shakeOffset(t)
                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ArenaBackground()
                        PuckRally(t: t - Self.rallyTime, space: space)
                            .opacity(Ease.clamp((t - Self.rallyTime) / 0.3) * (1 - out))
                        content(space, t: t, out: out)
                    }
                    .offset(x: space.length(shake.width), y: space.length(shake.height))

                    // ロゴの瞬間と、押した瞬間の白い光
                    Color.white.opacity(0.35 * flash(t, at: Self.logoTime, length: 0.15))
                    Color.white.opacity(0.4 * (tapTime.map { flash(t, at: $0, length: 0.2) } ?? 0))
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { start() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AIR HOCKEY PRO")
        .accessibilityHint("タップしてはじめる")
        .accessibilityAddTraits(.isButton)
        // VER の札と詳細のパネルは、画面全体を押す判定の上に重ねる（読み上げでも別の部品として扱う）
        .overlay {
            GeometryReader { geo in
                let space = BoardSpace(container: geo.size, design: Board.size)
                ZStack(alignment: .topLeading) {
                    VersionButton(space: space) { showsInfo = true }
                        .opacity(tapTime == nil ? 1 : 0)
                        .animation(.easeOut(duration: 0.2), value: tapTime == nil)
                        .allowsHitTesting(tapTime == nil && !showsInfo)
                        .position(space.point(VersionButton.center.x, VersionButton.center.y))
                    if showsInfo {
                        InfoPanel(space: space) { showsInfo = false }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .ignoresSafeArea()
        }
        .onAppear {
            startDate = Date()
            let sound = SoundPlayer.shared
            sound.play(.whoosh)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { sound.play(.whoosh) }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.logoTime) { sound.play(.titleHit) }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.badgeTime) { sound.play(.resultScore) }
            BGMPlayer.shared.play(.title, fadeIn: 0.1)
            // ナレーション：それまでに押されていたら鳴らさない。鳴り始めたら押されても最後まで鳴らす
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.voiceTime) {
                guard tapTime == nil else { return }
                sound.play(.titleVoice)
                BGMPlayer.shared.setDucked(true)
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.voiceLength) {
                    // 押されていれば BGM はもう消えている（HOME の曲を小さくしないように）
                    if tapTime == nil { BGMPlayer.shared.setDucked(false) }
                }
            }
        }
    }

    private func start() {
        guard tapTime == nil, !showsInfo else { return }
        tapTime = Date().timeIntervalSince(startDate)
        SoundPlayer.shared.play(.button)
        SoundPlayer.shared.play(.whoosh)
        BGMPlayer.shared.stop(fade: Self.exitLength)
        // 帯が飛び去る動きは、ContentView の切り替えの帯（CurtainOverlay）が覆うまでの間に見える
        onStart()
    }

    private func content(_ space: BoardSpace, t: Double, out: Double) -> some View {
        let exit = Ease.inCubic(out)

        return ZStack(alignment: .topLeading) {
            band(space, t: t, fromLeft: true, exit: exit)
            band(space, t: t, fromLeft: false, exit: exit)

            if t >= Self.logoTime {
                logo(space, t: t, out: out, exit: exit)
            }
            if t >= Self.badgeTime {
                let k = Ease.clamp((t - Self.badgeTime) / 0.26)
                ProBadge(space: space)
                    .scaleEffect((0.3 + 0.7 * Ease.outBack(k)) * (1 + 0.5 * exit))
                    .rotationEffect(.radians(-0.2 * (1 - Ease.outBack(k))))
                    .opacity(Ease.clamp((t - Self.badgeTime) / 0.06) * (1 - out))
                    .position(space.point(Self.badgeCenter.x, Self.badgeCenter.y))
            }

            prompt(space, t: t, out: out)
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    // MARK: - 帯

    private func band(_ space: BoardSpace, t: Double, fromLeft: Bool, exit: Double) -> some View {
        let range = fromLeft ? Self.redBand : Self.blueBand
        let direction: CGFloat = fromLeft ? -1 : 1
        let slideT = Ease.clamp((t - (fromLeft ? 0 : 0.1)) / 0.3)
        let offset = direction * (950 * (1 - Ease.outCubic(slideT)) + 1000 * exit)
        return SlantedBand(top: range.lowerBound, bottom: range.upperBound, fromLeft: fromLeft,
                           color: fromLeft ? Palette.redDark : Palette.blueDark, space: space) {
            EmptyView()
        }
        .offset(x: space.length(offset))
    }

    // MARK: - ロゴ

    private func logo(_ space: BoardSpace, t: Double, out: Double, exit: Double) -> some View {
        let local = t - Self.logoTime
        let k = Ease.clamp(local / 0.24)
        // 待機中はゆっくり呼吸する
        let breath = 1 + 0.012 * sin((t - 1.2) * 2.4) * Ease.clamp(t - 1.2)
        let wave = Ease.clamp(local / 0.55)
        let font = AppFont.teko(size: space.length(196), weight: 700)
        let center = space.point(Self.logoCenter.x, Self.logoCenter.y)

        return ZStack(alignment: .topLeading) {
            if wave < 1 {
                let r = 80 + 420 * Ease.outCubic(wave)
                Circle()
                    .stroke(.white, lineWidth: space.length(22 * (1 - wave)))
                    .frame(width: space.length(r * 2), height: space.length(r * 2))
                    .opacity(1 - wave)
                    .position(center)
            }

            let text = CenteredText(text: "AIR HOCKEY", font: font, color: .white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: space.length(820))
            text
                .overlay(shine(t).mask(text))
                .shadow(color: .black.opacity(0.6), radius: space.length(7),
                        x: space.length(6), y: space.length(6))
                .scaleEffect((1.8 - 0.8 * Ease.outBack(k)) * breath * (1 + 0.5 * exit))
                .opacity(Ease.clamp(local / 0.05) * (1 - out))
                .position(center)
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    /// ロゴを左から右へ横切る、斜めの金色の光の筋（文字の形で切り抜いて重ねる）
    private func shine(_ t: Double) -> some View {
        let local = t - Self.shineTime
        let p = local < 0 ? -1 : local.truncatingRemainder(dividingBy: Self.shineInterval) / 0.7
        let gold = Color(hex: 0xFFECAA).opacity(0.95)
        let center = -0.2 + 1.4 * p
        func at(_ x: Double) -> CGFloat { CGFloat(min(max(x, 0), 1)) }
        return LinearGradient(stops: [.init(color: .clear, location: at(center - 0.1)),
                                      .init(color: gold, location: at(center)),
                                      .init(color: .clear, location: at(center + 0.1))],
                              startPoint: UnitPoint(x: 0, y: 0.35), endPoint: UnitPoint(x: 1, y: 0.65))
            .opacity(p > 0 && p < 1 ? 1 : 0)
    }

    // MARK: - TAP TO START

    private func prompt(_ space: BoardSpace, t: Double, out: Double) -> some View {
        let appear = Ease.clamp((t - Self.promptTime) / 0.3) * (1 - out)
        let blink = 0.45 + 0.55 * (0.5 + 0.5 * cos((t - Self.promptTime) * 3.4))
        return ZStack(alignment: .topLeading) {
            CenteredText(text: "TAP TO START", font: AppFont.teko(size: space.length(74), weight: 600), color: .white)
                .fixedSize()
                .shadow(color: .black.opacity(0.6), radius: space.length(4))
                .opacity(appear * blink)
                .position(space.point(450, Self.promptY))
            Text("タップしてはじめる")
                .font(Font(AppFont.japanese(size: space.length(24), weight: 600) as CTFont))
                .foregroundStyle(Palette.backgroundText)
                .fixedSize()
                .opacity(appear * 0.7)
                .position(space.point(450, Self.promptY + 56))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    // MARK: - 揺れと光

    /// ロゴの直後 0.27 秒だけ画面を揺らす（盤面座標）
    private func shakeOffset(_ t: Double) -> CGSize {
        let local = t - Self.logoTime
        guard local > 0 && local < 0.27 else { return .zero }
        let amount = (1 - local / 0.27) * 12
        return CGSize(width: sin(t * 95) * amount, height: cos(t * 71) * amount)
    }

    private func flash(_ t: Double, at start: Double, length: Double) -> Double {
        guard t >= start else { return 0 }
        return Ease.clamp(1 - (t - start) / length)
    }
}

/// タイトルの「PRO」の札（START ボタンと同じ、黒い縁の中を赤と青に斜めに塗り分けたカプセル）
private struct ProBadge: View {
    let space: BoardSpace

    var body: some View {
        let rim = space.length(10)
        ZStack {
            Capsule().fill(.black)
                .shadow(color: .black.opacity(0.55), radius: space.length(8))
            ZStack(alignment: .top) {
                Palette.redDark
                SlantedHalf().fill(Palette.blueDark)
                Rectangle().fill(.white.opacity(0.14))
                    .frame(height: space.length(124 * 0.42))
            }
            .clipShape(Capsule())
            .padding(rim)
            CenteredText(text: "PRO", font: AppFont.teko(size: space.length(104), weight: 700), color: .white)
                .shadow(color: .black.opacity(0.5), radius: space.length(3),
                        x: space.length(4), y: space.length(4))
        }
        .frame(width: space.length(320), height: space.length(124))
    }
}

/// タイトルの後ろを飛び交うパック。画面全体を斜めに往復し、帯の裏もくぐる。
/// 軌跡は跳ね返った壁の側の色（左の壁＝赤、右の壁＝青）で、壁に当たると小さな輪が広がる
private struct PuckRally: View {
    /// 飛び始めてからの秒（負なら何も描かない）
    let t: Double
    let space: BoardSpace

    private static let area = CGRect(x: 80, y: 110, width: 740, height: 990)
    private static let speed = CGVector(dx: 640, dy: 560)
    private static let startY: Double = 760

    var body: some View {
        Canvas { context, _ in
            guard t >= 0 else { return }
            let width = Double(Self.area.width)
            let phase = Self.mod(t * Self.speed.dx, 2 * width)
            let movingRight = phase < width
            let color = movingRight ? Palette.redLight : Palette.blueLight

            // 軌跡（古いほど薄く小さく）
            for k in stride(from: 16, through: 1, by: -1) {
                let q = Self.position(t - Double(k) * 0.014)
                let r = 22 * (1 - Double(k) / 24)
                context.fill(circle(q, radius: r), with: .color(color.opacity(0.55 * (1 - Double(k) / 17))))
            }

            // 壁に当たった瞬間の輪
            let since = phase.truncatingRemainder(dividingBy: width) / Double(Self.speed.dx)
            if since < 0.3 && t > since {
                let k = since / 0.3
                context.stroke(circle(Self.position(t - since), radius: 24 + 60 * Ease.outCubic(k)),
                               with: .color(color.opacity(1 - k)), lineWidth: space.length(8 * (1 - k)))
            }

            // パック（打った側の色でぼんやり光る）
            let p = Self.position(t)
            var glow = context
            glow.addFilter(.shadow(color: color, radius: space.length(12)))
            glow.fill(circle(p, radius: 24), with: .color(Color(hex: 0x1A1A1A)))
            context.stroke(circle(p, radius: 24), with: .color(.white.opacity(0.8)), lineWidth: space.length(4))
        }
        .allowsHitTesting(false)
    }

    private func circle(_ center: CGPoint, radius: Double) -> Path {
        let c = space.point(center.x, center.y), r = space.length(radius)
        return Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    private static func mod(_ v: Double, _ m: Double) -> Double {
        let r = v.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }

    /// 端で跳ね返る往復（0〜length）
    private static func bounce(_ v: Double, length: Double) -> Double {
        let m = mod(v, 2 * length)
        return m < length ? m : 2 * length - m
    }

    private static func position(_ t: Double) -> CGPoint {
        CGPoint(x: Double(area.minX) + bounce(t * Double(speed.dx), length: Double(area.width)),
                y: Double(area.minY) + bounce(startY + t * Double(speed.dy), length: Double(area.height)))
    }
}
