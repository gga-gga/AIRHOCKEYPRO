import SwiftUI

/// 2 人対戦だけ、HOME の START のあと（対戦カードの前）に出す準備画面（iOS 版で追加）。
///
/// 名前の入力は縦に持って行うが、対戦ではタブレットを 2 人の間に置くことがあるので、その時間を取る。
/// - 真ん中は、2 人対戦の対戦中の文字と同じ横向き（反時計回りに 90°）。
///   タブレットを 2 人の間に置くアニメーションをくり返し、「GET READY」と置き方の説明を出す
/// - 両端に、それぞれの人に向けた READY ボタン（上の赤＝プレイヤー1 の人用は逆さ）。
///   押すと白く光って「相手を待っています…」。もう一度押すと取り消し
/// - 2 人とも押したら、少し見せてから暗くして対戦カードへ
struct ReadyView: View {
    let player1: String
    let player2: String
    let onFinish: () -> Void

    @State private var startDate = Date()
    @State private var redReady = false
    @State private var blueReady = false
    @State private var redReadyAt = Date.distantPast
    @State private var blueReadyAt = Date.distantPast
    /// 2 人とも押した時刻
    @State private var goAt: Date?
    @State private var cover: Double = 1

    /// 2 人とも押してから対戦カードへ移るまで（「はじめます！」を少し見せて暗くする）
    static let goLength = 0.6
    private static let darkenStart = 0.3

    /// それぞれの人の欄（名前・READY・説明）の中央の高さ。上の人の欄は画面の中心で 180° 回した位置
    private static let panelY: CGFloat = 1105

    var body: some View {
        ArenaScreen { space in
            TimelineView(.animation) { context in
                let now = context.date
                ZStack(alignment: .topLeading) {
                    // 上：赤（プレイヤー1）。上に座る人から読めるよう逆さ
                    ReadyPanel(label: "1P", name: player1, color: Palette.redDark, light: Palette.redLight,
                               isReady: redReady, readySince: now.timeIntervalSince(redReady ? redReadyAt : startDate),
                               otherReady: blueReady, locked: goAt != nil, space: space) { toggle(red: true) }
                        .rotationEffect(.degrees(180))
                        .position(space.point(450, Board.size.height - Self.panelY))

                    // 下：青（プレイヤー2）
                    ReadyPanel(label: "2P", name: player2, color: Palette.blueDark, light: Palette.blueLight,
                               isReady: blueReady, readySince: now.timeIntervalSince(blueReady ? blueReadyAt : startDate),
                               otherReady: redReady, locked: goAt != nil, space: space) { toggle(red: false) }
                        .position(space.point(450, Self.panelY))

                    // 真ん中（横向き）
                    center(space, now: now)
                        .rotationEffect(.degrees(-90))
                        .position(space.point(450, 650))

                    // 最後は暗くして対戦画面へ
                    let dark = goAt.map { Ease.clamp((now.timeIntervalSince($0) - Self.darkenStart) / (Self.goLength - Self.darkenStart)) } ?? 0
                    Color.black.opacity(dark)
                        .frame(width: space.container.width, height: space.container.height)
                        .allowsHitTesting(false)
                }
                .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
            }
        }
        .overlay(Color.black.opacity(cover).ignoresSafeArea().allowsHitTesting(false))
        .onAppear {
            startDate = Date()
            withAnimation(.easeOut(duration: 0.25)) { cover = 0 }
            BGMPlayer.shared.play(.ready)
        }
    }

    private func toggle(red: Bool) {
        guard goAt == nil else { return }
        if red {
            redReady.toggle()
            if redReady { redReadyAt = .now }
        } else {
            blueReady.toggle()
            if blueReady { blueReadyAt = .now }
        }
        if (red ? redReady : blueReady) {
            SoundPlayer.shared.play(.resultScore)
        }
        if redReady && blueReady {
            goAt = .now
            BGMPlayer.shared.stop(fade: Self.goLength)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.goLength) { onFinish() }
        }
    }

    // MARK: 真ん中（横向きの座標：右が画面の上＝赤の人、左が画面の下＝青の人）

    private static let centerSize = CGSize(width: 640, height: 560)

    private func center(_ space: BoardSpace, now: Date) -> some View {
        ZStack {
            VStack(spacing: 0) {
                CenteredText(text: "GET READY", font: AppFont.teko(size: space.length(72), weight: 700), color: .white)
                    .shadow(color: .black.opacity(0.6), radius: space.length(6), y: space.length(2))
                    .frame(height: space.length(110))
                SetupIllustration(elapsed: now.timeIntervalSince(startDate), space: space)
                    .frame(width: space.length(Self.centerSize.width), height: space.length(330))
                Text("タブレットを 2 人の間に置いてください")
                    .font(Font(AppFont.japanese(size: space.length(26)) as CTFont))
                    .foregroundStyle(.white)
                    .frame(height: space.length(48))
                Text("置けたら、それぞれ自分の READY を押す")
                    .font(Font(AppFont.japanese(size: space.length(20)) as CTFont))
                    .foregroundStyle(Palette.background)
                    .frame(height: space.length(36))
            }
        }
        .frame(width: space.length(Self.centerSize.width), height: space.length(Self.centerSize.height))
        .allowsHitTesting(false)
    }
}

// MARK: - それぞれの人の欄

private struct ReadyPanel: View {
    let label: String
    let name: String
    let color: Color
    let light: Color
    let isReady: Bool
    /// 押してからの秒数（押していなければ画面が出てからの秒数。枠の点滅に使う）
    let readySince: Double
    let otherReady: Bool
    /// 2 人とも押したあとは押せない
    let locked: Bool
    let space: BoardSpace
    let action: () -> Void

    static let size = CGSize(width: 600, height: 360)
    private static let buttonSize = CGSize(width: 540, height: 132)

    var body: some View {
        ZStack(alignment: .topLeading) {
            CenteredText(text: label, font: AppFont.teko(size: space.length(30), weight: 600), color: .white)
                .fixedSize()
                .position(at(30 + 12, 29))
            NamePlate(name: name, stripe: light, size: CGSize(width: 560, height: 88), space: space)
                .position(at(Self.size.width / 2, 95))
            Button(action: action) { button }
                .buttonStyle(PressScaleButtonStyle())
                .disabled(locked)
                .position(at(Self.size.width / 2, 235))
                .accessibilityLabel("\(label) \(name) の準備完了")
                .accessibilityValue(isReady ? "押した" : "まだ")
            Text(caption)
                .font(Font(AppFont.japanese(size: space.length(22)) as CTFont))
                .foregroundStyle(isReady ? Color.white : Palette.background)
                .position(at(Self.size.width / 2, 335))
        }
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
    }

    private var caption: String {
        guard isReady else { return "置けたら押してください" }
        return otherReady ? "はじめます！" : "相手を待っています…"
    }

    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: space.length(x), y: space.length(y))
    }

    /// 押していないときは自分の色で、白い枠がゆっくり点滅。押したら白く光って「✓ READY!」
    private var button: some View {
        let w = space.length(Self.buttonSize.width), h = space.length(Self.buttonSize.height)
        let rim = space.length(10)
        let pop = isReady ? 1 + 0.12 * sin(.pi * Ease.clamp(readySince / 0.25)) : 1
        let blink = 0.5 + 0.5 * sin(readySince * 5)
        return ZStack {
            Capsule().fill(.black)
                .shadow(color: isReady ? light : .black.opacity(0.5), radius: space.length(isReady ? 18 : 7))
            Capsule().fill(isReady ? Color.white : color)
                .padding(rim)
            if isReady {
                HStack(spacing: space.length(14)) {
                    Image(systemName: "checkmark")
                        .font(.system(size: space.length(44), weight: .black))
                    CenteredText(text: "READY!", font: AppFont.teko(size: space.length(84), weight: 700), color: color)
                        .fixedSize()
                }
                .foregroundStyle(color)
            } else {
                Capsule()
                    .strokeBorder(.white.opacity(0.25 + 0.35 * blink), lineWidth: space.length(4))
                    .padding(space.length(4))
                CenteredText(text: "READY", font: AppFont.teko(size: space.length(84), weight: 700), color: .white)
                    .fixedSize()
                    .shadow(color: .black.opacity(0.5), radius: space.length(3), y: space.length(2))
            }
        }
        .frame(width: w, height: h)
        .scaleEffect(pop)
    }
}

// MARK: - タブレットを 2 人の間に置くアニメーション

/// 上から見た絵（横向きの座標。右が赤の人、左が青の人）。3.6 秒でくり返す：
/// 0〜1 秒でタブレットを下から持ってきて、縦から横に向きを変えながら置く → 置いたところに輪 →
/// 左右から人（上から見た姿）が寄り、人からタブレットへ向かう矢印が流れる → 3.2 秒から絵全体が一度に薄れて最初から
private struct SetupIllustration: View {
    let elapsed: Double
    let space: BoardSpace

    static let loop = 3.6

    var body: some View {
        Canvas { ctx, size in
            let u = elapsed.truncatingRemainder(dividingBy: Self.loop)
            let fade = 1 - Ease.clamp((u - 3.2) / 0.4)
            ctx.translateBy(x: size.width / 2, y: size.height / 2)
            ctx.scaleBy(x: space.length(1), y: space.length(1))

            // 部品ごとに薄くすると、重なったところ（腕と肩、髪と額など）が透けてばらついて見えるので、
            // 絵全体を 1 枚の層に不透明で描き、層ごと fade で一度に薄くする
            ctx.opacity = fade
            ctx.drawLayer { layer in
                layer.opacity = 1

                // テーブル
                let table = Path(roundedRect: CGRect(x: -190, y: -120, width: 380, height: 240), cornerRadius: 24)
                layer.fill(table, with: .color(.white.opacity(0.06)))
                layer.stroke(table, with: .color(.white.opacity(0.12)), lineWidth: 3)

                // 人：左右から寄る。2 人を別の層に不透明で描き、層ごと people の濃さで重ねる
                let people = Ease.outCubic(Ease.clamp((u - 1.0) / 0.5))
                if people > 0 {
                    var c = layer
                    c.opacity = people
                    c.drawLayer { figures in
                        figures.opacity = 1
                        figure(&figures, x: 262 + 60 * (1 - people), color: Palette.redDark, faceRight: false)
                        figure(&figures, x: -262 - 60 * (1 - people), color: Palette.blueDark, faceRight: true)
                    }
                }

                // タブレット：下から持ってきて、縦から横に向きを変えながら置く
                let e = Ease.outCubic(Ease.clamp(u / 1.0))
                layer.drawLayer { c in
                    c.translateBy(x: 0, y: 240 * (1 - e))
                    c.rotate(by: .radians(-.pi / 2 * (1 - e)))
                    let s = 1.25 - 0.25 * e
                    c.scaleBy(x: s, y: s)
                    c.addFilter(.shadow(color: .black.opacity(0.6), radius: 15 * (1 - e) + 5, x: 0, y: 20 * (1 - e) + 4))
                    tablet(&c, width: 260, height: 170)
                }

                // 置いたときの輪
                let ring = Ease.clamp((u - 1.0) / 0.5)
                if u >= 1, ring < 1 {
                    let grow = 40 * ring
                    let path = Path(roundedRect: CGRect(x: -130 - grow, y: -85 - grow, width: 260 + grow * 2, height: 170 + grow * 2),
                                    cornerRadius: 18 + 20 * ring)
                    var c = layer
                    c.opacity = 1 - ring
                    c.stroke(path, with: .color(.white), lineWidth: 6 * (1 - ring))
                }

                // 人からタブレットへ向かう矢印（3 つが順に光る）
                if u > 1.5 {
                    for i in 0..<3 {
                        let a = 0.25 + 0.75 * max(0, sin((u * 3 - Double(i) * 0.5) * .pi * 0.66))
                        var c = layer
                        c.opacity = a * Ease.clamp((u - 1.5) / 0.3)
                        for side in [1.0, -1.0] {
                            let x = side * (178 - Double(i) * 18)
                            var p = Path()
                            p.move(to: CGPoint(x: x + side * 8, y: -14))
                            p.addLine(to: CGPoint(x: x - side * 6, y: 0))
                            p.addLine(to: CGPoint(x: x + side * 8, y: 14))
                            c.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// 肌と髪の色
    private static let skin = Color(hex: 0xF1C9A5)
    private static let hair = Color(hex: 0x2A2A2A)

    /// 上から見た人：肩、台へ伸ばした腕と台に置いた手。頭は髪の毛（上から見えるのはほぼ髪）で、台の側にだけ額がのぞく。
    /// faceRight なら右（台の側）を向く
    private func figure(_ ctx: inout GraphicsContext, x: CGFloat, color: Color, faceRight: Bool) {
        var c = ctx
        c.translateBy(x: x, y: 0)
        if !faceRight { c.scaleBy(x: -1, y: 1) }

        // 腕（黒い縁の太い線）。肩から台へ伸ばす
        let hands = [CGPoint(x: 58, y: -46), CGPoint(x: 58, y: 46)]
        for (i, shoulderY) in [-60.0, 60.0].enumerated() {
            let shoulder = CGPoint(x: -8, y: shoulderY)
            let hand = hands[i]
            var arm = Path()
            arm.move(to: shoulder)
            arm.addQuadCurve(to: hand, control: CGPoint(x: (shoulder.x + hand.x) / 2 + 6, y: shoulderY * 0.9))
            c.stroke(arm, with: .color(.black), style: StrokeStyle(lineWidth: 36, lineCap: .round, lineJoin: .round))
            c.stroke(arm, with: .color(color), style: StrokeStyle(lineWidth: 26, lineCap: .round, lineJoin: .round))
        }
        // 手
        for hand in hands {
            let path = Path(ellipseIn: CGRect(x: hand.x - 15, y: hand.y - 15, width: 30, height: 30))
            c.fill(path, with: .color(Self.skin))
            c.stroke(path, with: .color(.black), lineWidth: 4)
        }
        // 肩（体）と、背中側の薄い光
        let body = Path(ellipseIn: CGRect(x: -44, y: -80, width: 64, height: 160))
        c.fill(body, with: .color(color))
        c.stroke(body, with: .color(.black), lineWidth: 5)
        var shine = c
        shine.clip(to: body)
        shine.fill(Path(CGRect(x: -60, y: -90, width: 40, height: 180)), with: .color(.white.opacity(0.12)))
        // 頭：額（台の側）と髪の毛
        let head = Path(ellipseIn: CGRect(x: -27, y: -31, width: 62, height: 62))
        var face = c
        face.clip(to: head)
        face.fill(head, with: .color(Self.skin))
        face.fill(Path(ellipseIn: CGRect(x: -39, y: -32, width: 64, height: 64)), with: .color(Self.hair))
        c.stroke(head, with: .color(.black), lineWidth: 5)
    }

    /// 上から見たタブレット。画面には台の絵（右が赤・左が青）
    private func tablet(_ ctx: inout GraphicsContext, width w: CGFloat, height h: CGFloat) {
        ctx.fill(Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: 18), with: .color(Color(hex: 0x111111)))
        ctx.fill(Path(roundedRect: CGRect(x: -w / 2 + 10, y: -h / 2 + 10, width: w - 20, height: h - 20), cornerRadius: 10), with: .color(.white))
        ctx.fill(Path(CGRect(x: w / 2 - 16, y: -h * 0.18, width: 6, height: h * 0.36)), with: .color(Palette.redDark))
        ctx.fill(Path(CGRect(x: -w / 2 + 10, y: -h * 0.18, width: 6, height: h * 0.36)), with: .color(Palette.blueDark))
        var line = Path()
        line.move(to: CGPoint(x: 0, y: -h / 2 + 10))
        line.addLine(to: CGPoint(x: 0, y: h / 2 - 10))
        ctx.stroke(line, with: .color(Color(hex: 0x333333)), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
        ctx.stroke(Path(ellipseIn: CGRect(x: -h * 0.16, y: -h * 0.16, width: h * 0.32, height: h * 0.32)),
                   with: .color(Color(hex: 0x333333)), lineWidth: 2)
        for (x, color) in [(w * 0.28, Palette.redDark), (-w * 0.28, Palette.blueDark)] {
            ctx.fill(Path(ellipseIn: CGRect(x: x - h * 0.1, y: -h * 0.1, width: h * 0.2, height: h * 0.2)), with: .color(color))
        }
    }
}
