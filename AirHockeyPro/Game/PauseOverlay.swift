import SwiftUI

/// 中断画面（iOS 版で作り直し）。
///
/// - 盤面を暗くして押せなくし、その上に札を出す
/// - 札の上で赤と青の帯が左右から差し込んで PAUSE。下に、中断した人・得点・ルール（残り時間）
/// - CPU 対戦：真ん中に 1 枚。RESUME で閉じる
/// - 2 人対戦：上下の半分に、それぞれの人に向けて 1 枚ずつ（上の人のぶんは逆さ）。
///   2 人とも自分の READY を押したら閉じる（止めた人が一人で勝手に再開できないように）
/// - RETRY（最初からやり直す）と HOME（やめる）は、結果が記録されないことを確かめてから
/// - 閉じると、パックを止めたまま再開の 3・2・1（ResumeOverlay）
struct PauseOverlay: View {
    @ObservedObject var controller: GameController
    let player1: String
    let player2: String
    let isCPUMatch: Bool
    let rules: MatchRules
    let space: BoardSpace
    let onRetry: () -> Void
    let onExit: () -> Void

    @State private var shown = false
    @State private var redReady = false
    @State private var blueReady = false
    /// 2 人とも READY を押した（閉じるまでの少しの間、もう押せない）
    @State private var isClosing = false

    /// 2 人とも READY を押してから閉じるまで（2 人とも光った札を少し見せる）
    private static let closeDelay = 0.35

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 盤面を暗くして、試合の上を押せなくする
            Color(hex: 0x0A0A0A).opacity(shown ? 0.72 : 0)
                .frame(width: space.container.width, height: space.container.height)
                .contentShape(Rectangle())
                .onTapGesture {}

            if isCPUMatch {
                panel(.bottom)
                    .position(space.point(Board.center))
            } else {
                panel(.top)
                    .rotationEffect(.degrees(180))
                    .position(space.point(450, Board.size.height / 4))
                panel(.bottom)
                    .position(space.point(450, Board.size.height * 3 / 4))
            }
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        .onAppear {
            withAnimation(.easeOut(duration: 0.25)) { shown = true }
        }
    }

    private func panel(_ side: GameController.Side) -> some View {
        PausePanel(owner: side,
                   pausedBy: controller.pausedBy,
                   player1: player1, player2: player2,
                   score1: controller.score1, score2: controller.score2,
                   ruleTitle: ruleTitle, ruleDetail: ruleDetail,
                   isCPUMatch: isCPUMatch,
                   isReady: side == .top ? redReady : blueReady,
                   otherReady: side == .top ? blueReady : redReady,
                   locked: isClosing,
                   shown: shown,
                   space: space,
                   onResume: { resume(from: side) },
                   onRetry: onRetry,
                   onExit: onExit)
    }

    /// CPU 対戦はそのまま閉じる。2 人対戦は押した人の READY を切り替え、2 人そろったら閉じる
    private func resume(from side: GameController.Side) {
        guard !isClosing else { return }
        if isCPUMatch {
            isClosing = true
            controller.resume()
            return
        }
        if side == .top { redReady.toggle() } else { blueReady.toggle() }
        if (side == .top ? redReady : blueReady) {
            SoundPlayer.shared.play(.resultScore)
        }
        if redReady && blueReady {
            isClosing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDelay) { controller.resume() }
        }
    }

    // MARK: ルールの表示

    private var ruleTitle: String {
        if controller.isSuddenDeath { return "延長戦" }
        if let target = rules.targetScore { return "\(target) 点先取" }
        return "時間制 \(rules.length.clockText)"
    }

    private var ruleDetail: String {
        if controller.isSuddenDeath { return "次の 1 点で勝ち" }
        if rules.targetScore != nil { return rules.deuce ? "デュースあり" : "デュースなし" }
        guard let seconds = controller.remainingSeconds else { return "" }
        return String(format: "残り %d:%02d", seconds / 60, seconds % 60)
    }
}

// MARK: - 1 人ぶんの札

private struct PausePanel: View {
    /// この札を見る人（上の赤か下の青。CPU 対戦では下の人）
    let owner: GameController.Side
    let pausedBy: GameController.Side?
    let player1: String
    let player2: String
    let score1: Int
    let score2: Int
    let ruleTitle: String
    let ruleDetail: String
    let isCPUMatch: Bool
    let isReady: Bool
    let otherReady: Bool
    let locked: Bool
    let shown: Bool
    let space: BoardSpace
    let onResume: () -> Void
    let onRetry: () -> Void
    let onExit: () -> Void

    /// RETRY・HOME を押して、確かめている途中
    private enum Confirm { case retry, exit }
    @State private var confirm: Confirm?
    @State private var readyAt = Date.distantPast

    static let size = CGSize(width: 820, height: 620)

    private var ownColor: Color { owner == .top ? Palette.redDark : Palette.blueDark }
    private var ownLight: Color { owner == .top ? Palette.redLight : Palette.blueLight }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: space.length(44)).fill(.black)
                .shadow(color: .black.opacity(0.7), radius: space.length(18))
            RoundedRectangle(cornerRadius: space.length(34)).fill(Color(hex: 0x262626))
                .padding(space.length(10))

            header
            pausedLine
                .position(at(Self.size.width / 2, 182))
            scoreRow
                .position(at(Self.size.width / 2, 272))

            if let confirm {
                confirmArea(confirm)
            } else {
                buttons
            }
        }
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
        .scaleEffect(shown ? 1 : 0.94)
        .opacity(shown ? 1 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: confirm)
    }

    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: space.length(x), y: space.length(y))
    }

    private func japanese(_ text: String, size: CGFloat, color: Color) -> some View {
        Text(text)
            .font(Font(AppFont.japanese(size: space.length(size)) as CTFont))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    // MARK: 見出し（赤が左から、青が右から斜めに差し込んで PAUSE）

    private var header: some View {
        let w = Self.size.width, top: CGFloat = 40, bottom: CGFloat = 140, slant: CGFloat = 30
        let slide = space.length(w) * (shown ? 0 : 1)
        return ZStack(alignment: .topLeading) {
            PolygonShape(points: [at(10, top), at(w / 2 + 40 + slant, top),
                                  at(w / 2 + 40 - slant, bottom), at(10, bottom)])
                .fill(Palette.redDark)
                .offset(x: -slide)
            PolygonShape(points: [at(w / 2 - 40 + slant, top), at(w - 10, top),
                                  at(w - 10, bottom), at(w / 2 - 40 - slant, bottom)])
                .fill(Palette.blueDark)
                .offset(x: slide)
            CenteredText(text: "PAUSE", font: AppFont.teko(size: space.length(112), weight: 700), color: .white)
                .fixedSize()
                .shadow(color: .black.opacity(0.6), radius: space.length(4), x: space.length(3), y: space.length(3))
                .scaleEffect(shown ? 1 : 1.3)
                .position(at(w / 2, (top + bottom) / 2))
        }
        .frame(width: space.length(w), height: space.length(Self.size.height), alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: space.length(34)).inset(by: space.length(10)))
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: shown)
    }

    /// だれが止めたか（2 人対戦だけ。止めた本人の札には「あなたが中断しました」、相手の札には名前。
    /// CPU 対戦・アプリが裏に回ったときは「一時停止中」）
    @ViewBuilder
    private var pausedLine: some View {
        if let pausedBy, !isCPUMatch {
            HStack(spacing: space.length(12)) {
                Circle().fill(pausedBy == .top ? Palette.redLight : Palette.blueLight)
                    .frame(width: space.length(18), height: space.length(18))
                japanese(pausedBy == owner ? "あなたが中断しました"
                                           : "\(pausedBy == .top ? player1 : player2) が中断しました",
                         size: 26, color: .white)
            }
            .frame(maxWidth: space.length(Self.size.width - 120))
        } else {
            japanese("一時停止中", size: 26, color: .white)
        }
    }

    // MARK: 得点とルール

    private var scoreRow: some View {
        HStack(spacing: space.length(24)) {
            scoreSide(score1, name: player1, color: Palette.redDark)
            VStack(spacing: space.length(6)) {
                japanese(ruleTitle, size: 28, color: .white)
                japanese(ruleDetail, size: 20, color: Palette.background)
            }
            .frame(width: space.length(250))
            scoreSide(score2, name: player2, color: Palette.blueDark)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player1) \(score1) 対 \(player2) \(score2)。\(ruleTitle) \(ruleDetail)")
    }

    private func scoreSide(_ value: Int, name: String, color: Color) -> some View {
        VStack(spacing: space.length(8)) {
            Capsule().fill(.black)
                .overlay(Capsule().fill(color).padding(space.length(7)))
                .overlay(SevenSegmentNumber(value: value, space: space, upright: true, height: 52, color: .white))
                .frame(width: space.length(150), height: space.length(92))
            japanese(name, size: 18, color: Palette.backgroundText)
                .frame(width: space.length(190))
        }
    }

    // MARK: ボタン

    private var buttons: some View {
        ZStack(alignment: .topLeading) {
            if isCPUMatch {
                BigCapsuleButton(title: "RESUME", left: Palette.blueDark, right: Palette.blueLight,
                                 space: space, action: onResume)
                    .position(at(Self.size.width / 2, 432))
            } else {
                Button {
                    if !isReady { readyAt = .now }
                    onResume()
                } label: {
                    readyButton
                }
                .buttonStyle(PressScaleButtonStyle())
                .disabled(locked)
                .position(at(Self.size.width / 2, 425))
                .accessibilityLabel("再開の準備完了")
                .accessibilityValue(isReady ? "押した" : "まだ")
                japanese(readyCaption, size: 20, color: isReady ? .white : Palette.background)
                    .position(at(Self.size.width / 2, 500))
            }
            HStack(spacing: space.length(24)) {
                smallButton("RETRY", icon: "arrow.counterclockwise", fill: Palette.frame) { confirm = .retry }
                smallButton("HOME", icon: "house.fill", fill: Palette.frame) { confirm = .exit }
            }
            .position(at(Self.size.width / 2, 562))
        }
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height), alignment: .topLeading)
        .disabled(locked)
        .transition(.opacity)
    }

    private var readyCaption: String {
        guard isReady else { return "2 人とも READY を押すと再開" }
        return otherReady ? "再開します！" : "相手を待っています…（もう一度押すと取り消し）"
    }

    /// 押していないときは自分の色で、白い枠がゆっくり点滅。押したら白く光って「✓ READY!」
    private var readyButton: some View {
        TimelineView(.animation) { context in
            let since = context.date.timeIntervalSince(readyAt)
            let blink = 0.5 + 0.5 * sin(context.date.timeIntervalSinceReferenceDate * 5)
            let pop = isReady ? 1 + 0.12 * sin(.pi * Ease.clamp(since / 0.25)) : 1
            ZStack {
                Capsule().fill(.black)
                    .shadow(color: isReady ? ownLight : .black.opacity(0.5), radius: space.length(isReady ? 18 : 7))
                Capsule().fill(isReady ? Color.white : ownColor)
                    .padding(space.length(10))
                if isReady {
                    // 記号と文字の間を空けて、記号が文字にかからないように
                    HStack(spacing: space.length(18)) {
                        Image(systemName: "checkmark")
                            .font(.system(size: space.length(40), weight: .black))
                        CenteredText(text: "READY!", font: AppFont.teko(size: space.length(76), weight: 700), color: ownColor)
                            .fixedSize()
                    }
                    .foregroundStyle(ownColor)
                } else {
                    Capsule()
                        .strokeBorder(.white.opacity(0.25 + 0.35 * blink), lineWidth: space.length(4))
                        .padding(space.length(4))
                    CenteredText(text: "READY", font: AppFont.teko(size: space.length(76), weight: 700), color: .white)
                        .fixedSize()
                        .shadow(color: .black.opacity(0.5), radius: space.length(3), y: space.length(2))
                }
            }
            .frame(width: space.length(480), height: space.length(112))
            .scaleEffect(pop)
        }
    }

    /// 小さいボタン：左に白い丸の札（中の記号はボタンの色）、右に Teko の文字
    private func smallButton(_ title: String, icon: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: space.length(12)) {
                ZStack {
                    Circle().fill(.white)
                    Image(systemName: icon)
                        .font(.system(size: space.length(24), weight: .black))
                        .foregroundStyle(fill)
                }
                .frame(width: space.length(46), height: space.length(46))
                CenteredText(text: title, font: AppFont.teko(size: space.length(48), weight: 700), color: .white)
                    .fixedSize()
            }
            .foregroundStyle(.white)
            .frame(width: space.length(230), height: space.length(72))
            .background(Capsule().fill(fill))
            .background(Capsule().fill(.black).padding(-space.length(6)))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(title == "RETRY" ? "最初からやり直す" : "HOME に戻る")
    }

    // MARK: やめる・やり直すの確認

    private func confirmArea(_ kind: Confirm) -> some View {
        ZStack(alignment: .topLeading) {
            japanese(kind == .retry ? "最初からやり直しますか？" : "試合をやめて HOME に戻りますか？",
                     size: 30, color: .white)
                .frame(width: space.length(Self.size.width - 100))
                .position(at(Self.size.width / 2, 398))
            japanese("いまの試合の結果は記録されません", size: 20, color: Palette.background)
                .position(at(Self.size.width / 2, 446))
            HStack(spacing: space.length(24)) {
                smallButton(kind == .retry ? "RETRY" : "HOME",
                            icon: kind == .retry ? "arrow.counterclockwise" : "house.fill",
                            fill: Palette.redDark) {
                    kind == .retry ? onRetry() : onExit()
                }
                smallButton("BACK", icon: "chevron.backward", fill: Palette.frame) { confirm = nil }
                    .accessibilityLabel("中断画面に戻る")
            }
            .position(at(Self.size.width / 2, 540))
        }
        .frame(width: space.length(Self.size.width), height: space.length(Self.size.height), alignment: .topLeading)
        .disabled(locked)
        .transition(.opacity)
    }
}

// MARK: - 再開の 3・2・1

/// 中断画面を閉じたあと、パックを止めたまま数える 3・2・1（1 つ 0.5 秒）。
/// 盤面を少し暗くし、止まっているパックのまわりに輪を脈打たせて、どこから再開するか目に入れる。
/// 数字はカウントダウンと同じ向き（2 人対戦は横向き）
struct ResumeOverlay: View {
    @ObservedObject var clock: GameController.ResumeClock
    let rotation: Double
    let space: BoardSpace

    var body: some View {
        if let t = clock.elapsed {
            content(t)
                .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
                .maskedToPlaySurface(space)
                .allowsHitTesting(false)
        }
    }

    private func content(_ t: Double) -> some View {
        let step = GameController.resumeStep
        let length = GameController.resumeLength
        let index = min(max(Int(floor(t / step)), 0), GameController.resumeNumbers.count - 1)
        let local = t - Double(index) * step
        // 最後の 0.15 秒で暗さと輪を引く
        let fade = 1 - Ease.clamp((t - (length - 0.15)) / 0.15)
        let pulse = (max(t, 0).truncatingRemainder(dividingBy: step)) / step
        let puck = space.point(clock.puck)
        let r = space.length(GameEngine.puckRadius)

        return ZStack(alignment: .topLeading) {
            Color.black.opacity(0.3 * fade)

            // 止まっているパックのまわりの輪（数字に合わせて広がる）
            Circle()
                .stroke(.white, lineWidth: space.length(5 * (1 - pulse) + 1))
                .frame(width: r * 2 * (1.6 + 2.2 * pulse), height: r * 2 * (1.6 + 2.2 * pulse))
                .opacity((1 - pulse) * fade)
                .position(puck)
            Circle()
                .stroke(.white.opacity(0.9), lineWidth: space.length(4))
                .frame(width: r * 3.2, height: r * 3.2)
                .opacity(fade)
                .position(puck)

            if t >= 0 {
                let scale = 0.6 + 0.4 * Ease.outBack(Ease.clamp(local / 0.15))
                let alpha = Ease.clamp(local / 0.06) * (1 - Ease.clamp((local - step + 0.08) / 0.08))
                CenteredText(text: "\(GameController.resumeNumbers[index])",
                             font: AppFont.teko(size: space.length(150), weight: 600),
                             color: .white)
                    .fixedSize()
                    .shadow(color: .black.opacity(0.4), radius: space.length(6))
                    .scaleEffect(scale)
                    .opacity(alpha)
                    .rotationEffect(.degrees(rotation))
                    .position(space.point(Board.center))
            }
        }
    }
}
