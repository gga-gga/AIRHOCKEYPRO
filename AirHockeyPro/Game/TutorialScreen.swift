import SwiftUI
import UIKit

/// チュートリアルの画面（iOS 版で追加）。対戦画面と同じ台・マレット・パックの上に、
/// 上の端にやることの札、盤面に目印の輪・手のお手本・大きさのメーター、できたら CLEAR の印を重ねる。
/// 縦に持った向きで、自分は下側（青）。相手のマレットはいない。進め方は TutorialController
struct TutorialScreen: View {
    /// やめた・終わった（HOME へ）
    let onExit: () -> Void

    @StateObject private var tutorial = TutorialController()

    var body: some View {
        TutorialBoard(tutorial: tutorial, game: tutorial.game, onExit: onExit)
            .onAppear {
                tutorial.start()
                BGMPlayer.shared.play(.ready)
            }
    }
}

private struct TutorialBoard: View {
    @ObservedObject var tutorial: TutorialController
    @ObservedObject var game: GameController
    let onExit: () -> Void

    @Environment(\.scenePhase) private var scenePhase

    private var step: TutorialController.Step { tutorial.step }
    /// 札（ルール・終わり）を出していて、盤面を触らせないとき
    private var showsCard: Bool { step == .rules || step == .finish }
    /// 手のお手本を見せるとき：見る番と、やる番のヒント（指を置いている間・できたあと・中断中は消す）
    private var showsDemo: Bool {
        (tutorial.phase == .watch || tutorial.showsHint) && !tutorial.isTouching
            && tutorial.clearedAt == nil && !game.isPaused && !showsCard
    }

    var body: some View {
        GeometryReader { geo in
            let space = BoardSpace(container: geo.size, design: Board.size)

            ZStack(alignment: .topLeading) {
                PlayBackground()
                    .frame(width: geo.size.width, height: geo.size.height)

                ZStack {
                    GameTableView(showsTopPauseBase: false)
                    // MOVE の目印は台の上・マレットとパックの下に描く（目印に入ったマレットが隠れないように）
                    if step == .move {
                        TargetRings(index: tutorial.targetIndex, cleared: tutorial.clearedAt != nil,
                                    reachedAt: tutorial.targetReachedAt, space: space)
                    }
                    GameViewRepresentable(controller: game)
                    // ターゲットに入った瞬間の印は、マレットより上に出す（マレットで隠れないように）
                    if step == .move {
                        TargetClearPop(index: tutorial.targetIndex, cleared: tutorial.clearedAt != nil,
                                       reachedAt: tutorial.targetReachedAt, space: space)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .shakesWithTable(strength: game.shakeStrength, count: game.shakeCount, space: space)

                // 名前・大きさのメーター・中断ボタンは台の枠に載っているので、台と一緒に揺らす
                PlayerNameLabel(name: "YOU", space: space)
                    .position(space.point(Board.center.x, 2 * Board.midY - 182.5))
                    .shakesWithTable(strength: game.shakeStrength, count: game.shakeCount, space: space)

                if step == .resize {
                    LimitRing(engine: game.engine, space: space)
                }
                if step == .resize || step == .shoot || step == .defend {
                    SizeMeter(engine: game.engine, smashMark: step == .shoot && tutorial.isSmashStage, space: space)
                        .position(space.point(858, 870))
                        .shakesWithTable(strength: game.shakeStrength, count: game.shakeCount, space: space)
                }
                if step == .shoot {
                    HitTagView(tag: tutorial.hitTag, space: space)
                }

                // 手のお手本
                TutorialHands(step: step, smash: tutorial.isSmashStage, targetIndex: tutorial.targetIndex,
                              engine: game.engine, start: tutorial.demoStartedAt, space: space)
                    .opacity(showsDemo ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: showsDemo)

                // 見る番の WATCH・やる番のヒントの札（盤面の上の陣地）
                if showsDemo, let cycle = TutorialController.demoCycle(step, smash: tutorial.isSmashStage) {
                    WatchBanner(hint: tutorial.phase == .play, startedAt: tutorial.demoStartedAt,
                                duration: cycle * Double(tutorial.isSmashStage ? 1 : TutorialController.watchCycles),
                                space: space)
                        .position(space.point(Board.center.x, 330))
                        .transition(.opacity)
                }
                if let playStartedAt = tutorial.playStartedAt, tutorial.clearedAt == nil {
                    YourTurnBanner(at: playStartedAt, space: space)
                        .position(space.point(Board.center.x, Board.midY - 110))
                }

                ToastView(toast: tutorial.toast, space: space)
                    .position(space.point(Board.center.x, Board.midY))

                if let clearedAt = tutorial.clearedAt {
                    ClearStamp(at: clearedAt, space: space)
                        .position(space.point(Board.center.x, Board.midY - 120))
                }

                PauseCircleButton(space: space, color: Palette.blueDark,
                                  isEnabled: !game.isPaused && !showsCard && tutorial.phase == .play) { game.pause(by: .bottom) }
                    .position(space.point(PauseButtonPosition.bottom))
                    .shakesWithTable(strength: game.shakeStrength, count: game.shakeCount, space: space)

                if game.isPaused {
                    Color(hex: 0x0A0A0A).opacity(0.72)
                        .frame(width: geo.size.width, height: geo.size.height)
                    PracticePauseCard(space: space) { tutorial.resumeFromPause() }
                        .position(space.point(Board.center.x, Board.midY))
                } else if step == .rules {
                    Color(hex: 0x0A0A0A).opacity(0.72)
                        .frame(width: geo.size.width, height: geo.size.height)
                    RulesCard(space: space) { tutorial.finishRules() }
                        .position(space.point(Board.center.x, Board.midY + 40))
                } else if step == .finish {
                    Color(hex: 0x0A0A0A).opacity(0.72)
                        .frame(width: geo.size.width, height: geo.size.height)
                    FinishCard(space: space, onHome: onExit, onAgain: { tutorial.restart() })
                        .position(space.point(Board.center.x, Board.midY))
                }

                // 上の札は暗い幕より前に置く（ルール・中断・終わりの札を出しているときも、いまのステップが見えるように）
                GuideCard(tutorial: tutorial, game: game, space: space, onSkip: { tutorial.skipStep() })
                    .position(space.point(450, 132))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .defersSystemGestures(on: .all)
        .persistentSystemOverlays(.hidden)
        .animation(.easeOut(duration: 0.2), value: showsDemo)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { game.pause() }
        }
        .onChange(of: step) { _, next in
            if next == .finish { UserDefaults.standard.set(true, forKey: TutorialStore.completedKey) }
        }
    }
}

/// チュートリアルを見たか・案内を出したか（iPad に保存）
enum TutorialStore {
    /// 最後まで終えた
    static let completedKey = "tutorialCompleted"
    /// はじめて HOME に来たときの案内を出した
    static let offeredKey = "tutorialOffered"
}

/// チェックの印（左の短い辺から右上へ）。trim で描いていける
private struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.52))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.minY + rect.height * 0.8))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.92, y: rect.minY + rect.height * 0.2))
        return p
    }
}

// MARK: - やることの札（上の端）

/// 左に STEP と見出し、右にやること（白い文）と、やることのチップ（できたら青くなってチェック）。
/// いちばん下に 6 つの区切りの進み具合、右上に SKIP
private struct GuideCard: View {
    @ObservedObject var tutorial: TutorialController
    @ObservedObject var game: GameController
    let space: BoardSpace
    let onSkip: () -> Void

    static let size = CGSize(width: 840, height: 230)

    enum ChipState { case done, current, pending }
    struct Chip: Identifiable {
        let id: Int
        let label: String
        let state: ChipState
    }

    private var title: String {
        switch tutorial.step {
        case .move: return "MOVE"
        case .resize: return "SIZE"
        case .shoot: return tutorial.isSmashStage ? "SMASH" : "SHOOT"
        case .defend: return "DEFEND"
        case .pause: return "PAUSE"
        case .rules: return "RULES"
        case .finish: return "FINISH"
        }
    }

    private var line: String {
        switch tutorial.step {
        case .move: return "2 本指を置いて、\nマレットをターゲットへ運ぼう"
        case .resize: return "指の間を広げると大きく、\n狭めると小さくなる"
        case .shoot:
            return tutorial.isSmashStage
                ? "球の速さはマレットの大きさ次第。\n小さくして打とう"
                : "そっと当てるだけで打てる。\n相手のゴールを狙おう"
        case .defend: return "大きくすると守りやすい。\n向かってくるパックをはじき返そう"
        case .pause: return "左下の中断ボタンを長押しして、\n試合を止めよう"
        case .rules: return "勝ち方とルールを確かめよう"
        case .finish: return ""
        }
    }

    private var chips: [Chip] {
        let cleared = tutorial.clearedAt != nil
        func make(_ labels: [String], _ state: (Int) -> ChipState) -> [Chip] {
            labels.enumerated().map { Chip(id: $0.offset, label: $0.element, state: cleared ? .done : state($0.offset)) }
        }
        switch tutorial.step {
        case .move:
            let i0 = tutorial.targetIndex
            return make(["TARGET 1", "TARGET 2", "TARGET 3"]) { $0 < i0 ? .done : $0 == i0 ? .current : .pending }
        case .resize:
            let done = [tutorial.reachedMax, tutorial.reachedMin]
            return make(["いちばん大きく", "いちばん小さく"]) { done[$0] ? .done : .current }
        case .shoot:
            let smash = tutorial.isSmashStage
            return make(["ゴールに入れる", "小さくして決める"]) { i in
                i == 0 ? (smash ? .done : .current) : (smash ? .current : .pending)
            }
        case .defend:
            let saves = tutorial.saves
            return make(["1 回目", "2 回目", "3 回目"]) { $0 < saves ? .done : $0 == saves ? .current : .pending }
        case .pause:
            let paused = game.isPaused
            return make(["長押しで止める", "RESUME で戻る"]) { i in
                i == 0 ? (paused ? .done : .current) : (paused ? .current : .pending)
            }
        case .rules:
            return make(["読んだら NEXT"]) { _ in .current }
        case .finish:
            return []
        }
    }

    var body: some View {
        let w = Self.size.width, h = Self.size.height
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: space.length(36)).fill(.black)
                .shadow(color: .black.opacity(0.55), radius: space.length(10))
            RoundedRectangle(cornerRadius: space.length(28)).fill(Color(hex: 0x262626))
                .padding(space.length(8))

            // 左：STEP と見出し
            VStack(alignment: .leading, spacing: 0) {
                CenteredText(text: tutorial.step.number.map { "STEP \($0) / \(TutorialController.Step.count)" } ?? "TUTORIAL",
                             font: AppFont.teko(size: space.length(30), weight: 600), color: Palette.blueLight)
                    .fixedSize()
                CenteredText(text: title, font: AppFont.teko(size: space.length(70), weight: 700), color: .white)
                    .fixedSize()
            }
            .frame(width: space.length(200), alignment: .leading)
            .position(x: space.length(130), y: space.length(100))

            // 右：やること（SKIP の左まで）
            Text(line)
                .font(Font(AppFont.japanese(size: space.length(26)) as CTFont))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .lineSpacing(space.length(2))
                .frame(width: space.length(430), height: space.length(76), alignment: .leading)
                .position(x: space.length(270 + 215), y: space.length(70))

            // その下：やることのチップ
            HStack(spacing: space.length(10)) {
                ForEach(chips) { chip in
                    ChipView(chip: chip, space: space)
                }
            }
            .frame(width: space.length(560), alignment: .leading)
            .position(x: space.length(270 + 280), y: space.length(145))
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: chips.map(\.state))

            // 右上：SKIP。いまのステップだけ飛ばして次へ（終わりの札を出しているときは、もう飛ばす先がないので出さない）
            if tutorial.step != .finish {
                Button(action: onSkip) {
                    CenteredText(text: "SKIP", font: AppFont.teko(size: space.length(28), weight: 600), color: .white)
                        .frame(width: space.length(88), height: space.length(40))
                        .background(Capsule().fill(Color(hex: 0x4A4A4A)))
                }
                .buttonStyle(PressScaleButtonStyle())
                // 札の内側（縁 8・角の丸み 28）に収まるように、右上の角から離す
                .position(x: space.length(w - 100), y: space.length(41))
                .accessibilityLabel("このステップを飛ばす")
            }

            // 下：進み具合（6 つの区切り）
            HStack(spacing: space.length(8)) {
                ForEach(0..<TutorialController.Step.count, id: \.self) { i in
                    Capsule()
                        .fill(i < tutorial.step.rawValue ? Palette.blueLight
                              : i == tutorial.step.rawValue ? .white : Color(hex: 0x4A4A4A))
                        .frame(width: space.length(116), height: space.length(8))
                }
            }
            .position(x: space.length(w / 2), y: space.length(h - 22))
        }
        .frame(width: space.length(w), height: space.length(h))
        .animation(.easeOut(duration: 0.2), value: tutorial.step)
    }
}

/// やることのチップ：左の丸（まだ＝灰色の輪、いま＝青い輪と点、できた＝白い丸に青いチェック）と短い文
private struct ChipView: View {
    let chip: GuideCard.Chip
    let space: BoardSpace

    var body: some View {
        let done = chip.state == .done, current = chip.state == .current
        HStack(spacing: space.length(8)) {
            ZStack {
                if done {
                    Circle().fill(.white)
                    CheckShape()
                        .stroke(Palette.blueDark, style: StrokeStyle(lineWidth: space.length(4.5), lineCap: .round, lineJoin: .round))
                        .padding(space.length(7))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                } else {
                    Circle().strokeBorder(current ? Palette.blueLight : Color(hex: 0x5A5A5A), lineWidth: space.length(3))
                    if current {
                        Circle().fill(Palette.blueLight).padding(space.length(9))
                    }
                }
            }
            .frame(width: space.length(30), height: space.length(30))

            // 英字だけの札（TARGET 1 など）は細身の Teko で、3 つ並べても札からはみ出さないように
            let labelColor = chip.state == .pending ? Color(hex: 0x7A7A7A) : .white
            if chip.label.allSatisfy(\.isASCII) {
                CenteredText(text: chip.label, font: AppFont.teko(size: space.length(27), weight: 600), color: labelColor)
                    .fixedSize()
            } else {
                Text(chip.label)
                    .font(Font(AppFont.japanese(size: space.length(20)) as CTFont))
                    .foregroundStyle(labelColor)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.leading, space.length(8))
        .padding(.trailing, space.length(16))
        .frame(height: space.length(46))
        .background(Capsule().fill(done ? Palette.blueDark : Color(hex: current ? 0x333333 : 0x2E2E2E)))
        .overlay(Capsule().strokeBorder(Palette.blueLight.opacity(current ? 1 : 0), lineWidth: space.length(2.5)))
        .scaleEffect(done ? 1 : 0.97)
    }
}

// MARK: - 目印の輪（動かすステップ）

/// まだの輪は灰色の点線と番号、いま目指す輪は脈打つ青い輪。入った輪は青い丸に白いチェック（入った瞬間にはずむ）
private struct TargetRings: View {
    /// 目印の輪の半径：いちばん大きいマレットよりひと回り大きく（マレットが上に乗っても輪が外にのぞく）
    static var radius: CGFloat { GameEngine.maxMalletRadius + 10 }

    let index: Int
    let cleared: Bool
    /// 最後にターゲットに入った時刻
    let reachedAt: Date?
    let space: BoardSpace

    var body: some View {
        TimelineView(.animation) { timeline in
            let now = timeline.date
            let t = now.timeIntervalSinceReferenceDate
            Canvas { context, _ in
                let doneCount = cleared ? TutorialController.targets.count : index
                for (i, target) in TutorialController.targets.enumerated() {
                    let c = space.point(target)
                    let r = space.length(Self.radius)
                    if i < doneCount {
                        let since = i == doneCount - 1 ? reachedAt.map { now.timeIntervalSince($0) } ?? 9 : 9
                        // できた目印は輪いっぱいの青い円に替わる（マレットが乗っていても、まわりが青くのぞく）
                        // 青い円が広がり、そのあと一度ふくらんで弾む
                        let grow = CGFloat(Ease.outBack(Ease.clamp(since / 0.35)))
                        let bump = since > 0.35 && since < 0.65 ? CGFloat(sin((since - 0.35) / 0.3 * .pi)) * 0.12 : 0
                        let dr = r * grow * (1 + bump)
                        guard dr > 0.5 else { continue }
                        let disk = Path(ellipseIn: CGRect(x: c.x - dr, y: c.y - dr, width: dr * 2, height: dr * 2))
                        context.fill(disk, with: .color(Palette.blueDark))
                        context.stroke(disk, with: .color(.white), lineWidth: space.length(4))
                        // 縁を明るい青の光がぐるりと一周する（輪はマレットより大きいので、マレットが乗っていても外側に見える）
                        if since < 0.65 {
                            let sweep = Ease.outCubic(Ease.clamp(since / 0.4))
                            var arc = Path()
                            arc.addArc(center: c, radius: dr - space.length(5), startAngle: .degrees(-90),
                                       endAngle: .degrees(-90 + 360 * sweep), clockwise: false)
                            let fade = since < 0.45 ? 1 : max(0, 1 - (since - 0.45) / 0.2)
                            context.stroke(arc, with: .color(Palette.blueLight.opacity(fade)),
                                           style: StrokeStyle(lineWidth: space.length(10), lineCap: .round))
                        }
                        // 弾むときに外側へにじむ光
                        if bump > 0 {
                            let gr = dr + space.length(8)
                            context.stroke(Path(ellipseIn: CGRect(x: c.x - gr, y: c.y - gr, width: gr * 2, height: gr * 2)),
                                           with: .color(Palette.blueLight.opacity(Double(bump / 0.12) * 0.7)),
                                           lineWidth: space.length(12))
                        }
                        var check = Path()
                        check.move(to: CGPoint(x: c.x - dr * 0.42, y: c.y + dr * 0.02))
                        check.addLine(to: CGPoint(x: c.x - dr * 0.1, y: c.y + dr * 0.34))
                        check.addLine(to: CGPoint(x: c.x + dr * 0.44, y: c.y - dr * 0.3))
                        let drawn = Ease.clamp((since - 0.08) / 0.22)
                        context.stroke(check.trimmedPath(from: 0, to: drawn), with: .color(.white),
                                       style: StrokeStyle(lineWidth: space.length(7), lineCap: .round, lineJoin: .round))
                    } else if i == index {
                        // いま目指す輪：脈打つ外側の輪と、塗り
                        let k = (t * 1.4).truncatingRemainder(dividingBy: 1)
                        let pr = r * (1 + 0.5 * CGFloat(k))
                        context.stroke(Path(ellipseIn: CGRect(x: c.x - pr, y: c.y - pr, width: pr * 2, height: pr * 2)),
                                       with: .color(Palette.blueLight.opacity(0.6 * (1 - k))), lineWidth: space.length(4))
                        let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                        context.fill(ring, with: .color(Palette.blueLight.opacity(0.18)))
                        context.stroke(ring, with: .color(Palette.blueLight), lineWidth: space.length(6))
                        number(i, at: c, color: Palette.blueDark, in: &context)
                    } else {
                        let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                        context.stroke(ring, with: .color(Color(hex: 0x8A8A8A).opacity(0.6)),
                                       style: StrokeStyle(lineWidth: space.length(4), dash: [space.length(10), space.length(8)]))
                        number(i, at: c, color: Color(hex: 0x8A8A8A), in: &context)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func number(_ i: Int, at c: CGPoint, color: Color, in context: inout GraphicsContext) {
        context.draw(Text("\(i + 1)").font(Font(AppFont.teko(size: space.length(40), weight: 700) as CTFont))
                        .foregroundColor(color),
                     at: CGPoint(x: c.x, y: c.y + space.length(3)))
    }
}

/// ターゲットに入った瞬間の印（マレットより上に描く）。輪の中が白く光り、輪から外へ光が広がる
private struct TargetClearPop: View {
    let index: Int
    let cleared: Bool
    let reachedAt: Date?
    let space: BoardSpace

    static let duration: Double = 0.5

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let doneCount = cleared ? TutorialController.targets.count : index
                guard doneCount > 0, let reachedAt else { return }
                let since = timeline.date.timeIntervalSince(reachedAt)
                guard since >= 0, since < Self.duration else { return }
                let c = space.point(TutorialController.targets[doneCount - 1])
                let r = space.length(TargetRings.radius)

                // 入った瞬間に輪の中が白く光り、輪から外へ光が広がって消える
                if since < 0.25 {
                    let disk = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                    context.fill(disk, with: .color(.white.opacity(0.5 * (1 - since / 0.25))))
                }
                if since < 0.5 {
                    let k = since / 0.5
                    let br = r * (1 + 0.8 * CGFloat(Ease.outCubic(k)))
                    context.stroke(Path(ellipseIn: CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)),
                                   with: .color(Palette.blueLight.opacity(1 - k)),
                                   lineWidth: space.length(CGFloat(2 + 10 * (1 - k))))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 大きさのメーター（右の端）・いっぱいの印

private enum MalletLimit {
    /// いちばん大きい・小さいとみなす幅
    static let tolerance = 0.5 * Board.unit
    static func isMax(_ r: CGFloat) -> Bool { r >= GameEngine.maxMalletRadius - tolerance }
    static func isMin(_ r: CGFloat) -> Bool { r <= GameEngine.minMalletRadius + tolerance }
}

/// 下から伸びる青い棒。いちばん大きく・小さくしたときは棒が白く光り、端の「大」「小」が MAX・MIN の札に替わる
private struct SizeMeter: View {
    let engine: GameEngine
    /// 打つステップの 2 段目：速い球になる大きさの範囲に印を付ける
    let smashMark: Bool
    let space: BoardSpace

    static let height: CGFloat = 300

    var body: some View {
        TimelineView(.animation) { _ in
            let r = engine.snapshot.blue.radius
            let k = (r - GameEngine.minMalletRadius) / (GameEngine.maxMalletRadius - GameEngine.minMalletRadius)
            let atMax = MalletLimit.isMax(r), atMin = MalletLimit.isMin(r)
            let h = Self.height
            ZStack(alignment: .bottom) {
                Capsule().fill(.black)
                Capsule().fill(Color(hex: 0x3A3A3A)).padding(space.length(6))
                if smashMark {
                    let mk = (TutorialController.smashRadius - GameEngine.minMalletRadius)
                        / (GameEngine.maxMalletRadius - GameEngine.minMalletRadius)
                    Capsule().fill(Palette.redLight.opacity(0.35))
                        .frame(height: space.length(max(24, (h - 12) * mk + 12)))
                        .padding(space.length(6))
                }
                Capsule().fill(atMax || atMin ? Color.white : Palette.blueLight)
                    .frame(height: space.length(max(24, (h - 12) * k + 12)))
                    .padding(space.length(6))
                    .shadow(color: Palette.blueLight.opacity(atMax || atMin ? 0.9 : 0), radius: space.length(10))
            }
            .frame(width: space.length(44), height: space.length(h))
            .overlay(alignment: .top) {
                endLabel("大", tag: "MAX", lit: atMax).offset(y: -space.length(38))
            }
            .overlay(alignment: .bottom) {
                endLabel("小", tag: "MIN", lit: atMin).offset(y: space.length(38))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func endLabel(_ text: String, tag: String, lit: Bool) -> some View {
        ZStack {
            if lit {
                CenteredText(text: tag, font: AppFont.teko(size: space.length(28), weight: 700), color: .white)
                    .fixedSize()
                    .frame(width: space.length(70), height: space.length(36))
                    .background(Capsule().fill(Palette.blueDark))
                    .overlay(Capsule().strokeBorder(Palette.blueLight, lineWidth: space.length(3)))
            } else {
                Text(text)
                    .font(Font(AppFont.japanese(size: space.length(22)) as CTFont))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: space.length(70), height: space.length(36))
    }
}

/// 大きさのステップで、マレットがいちばん大きい・小さいときに、まわりに脈打つ輪と MAX・MIN の札を出す
private struct LimitRing: View {
    let engine: GameEngine
    let space: BoardSpace

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, _ in
                let m = engine.snapshot.blue
                let atMax = MalletLimit.isMax(m.radius), atMin = MalletLimit.isMin(m.radius)
                guard atMax || atMin else { return }
                let c = space.point(m.position)
                let r0 = space.length(m.radius + 7)
                context.stroke(Path(ellipseIn: CGRect(x: c.x - r0, y: c.y - r0, width: r0 * 2, height: r0 * 2)),
                               with: .color(Palette.blueLight), lineWidth: space.length(4))
                let k = (t * 1.6).truncatingRemainder(dividingBy: 1)
                let r1 = r0 + space.length(16) * CGFloat(k)
                context.stroke(Path(ellipseIn: CGRect(x: c.x - r1, y: c.y - r1, width: r1 * 2, height: r1 * 2)),
                               with: .color(Palette.blueLight.opacity(0.8 * (1 - k))), lineWidth: space.length(4))
                // マレットの上に MAX・MIN
                let p = CGPoint(x: c.x, y: c.y - r0 - space.length(34))
                let pill = CGRect(x: p.x - space.length(42), y: p.y - space.length(19), width: space.length(84), height: space.length(38))
                context.fill(Path(roundedRect: pill, cornerRadius: space.length(19)), with: .color(Palette.blueDark))
                context.draw(Text(atMax ? "MAX" : "MIN")
                                .font(Font(AppFont.teko(size: space.length(32), weight: 700) as CTFont))
                                .foregroundColor(.white),
                             at: CGPoint(x: p.x, y: p.y + space.length(3)))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 手のお手本

/// 上から見た右手のイラストで、そのステップの指の動きを見せる。マレットの影も一緒に動かす
private struct TutorialHands: View {
    let step: TutorialController.Step
    let smash: Bool
    /// 動かすステップで、いま目指している輪
    let targetIndex: Int
    let engine: GameEngine
    let start: Date
    let space: BoardSpace

    /// 1 回のお手本の長さ
    private var cycle: Double { TutorialController.demoCycle(step, smash: smash) ?? 2.8 }

    private struct Pose {
        /// 指先（盤面座標）。1 本か 2 本
        var tips: [CGPoint]
        /// 指が盤面に触れているか
        var pressed: Bool
        var alpha: Double
        /// 一緒に動かすマレットの影（中心・半径）
        var ghost: (CGPoint, CGFloat)?
        /// 中断ボタンの長押しの進み具合（0〜1）
        var hold: Double?
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            Canvas { context, _ in
                guard let pose = pose(at: t.truncatingRemainder(dividingBy: cycle)) else { return }
                draw(pose, time: t, in: &context)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: 動き

    private func pose(at u: Double) -> Pose? {
        let mallet = engine.snapshot.blue
        let home = mallet.position, r0 = mallet.radius
        // 現れる・押す・離す・消える
        let alpha = Ease.clamp(u / 0.25) * (1 - Ease.clamp((u - (cycle - 0.4)) / 0.3))
        let pressed = u > 0.35 && u < cycle - 0.55

        func lerp(_ a: CGPoint, _ b: CGPoint, _ k: Double) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * CGFloat(k), y: a.y + (b.y - a.y) * CGFloat(k))
        }
        func twoTips(_ c: CGPoint, spread: CGFloat) -> [CGPoint] {
            [CGPoint(x: c.x - spread, y: c.y + spread * 0.15), CGPoint(x: c.x + spread, y: c.y - spread * 0.15)]
        }
        /// 指の間隔（半分）とマレットの半径の対応：ふつう 25 で間隔 36
        func spread(for r: CGFloat) -> CGFloat { 36 * r / GameEngine.initialMalletRadius }

        switch step {
        case .move:
            let target = TutorialController.targets[min(targetIndex, TutorialController.targets.count - 1)]
            let k = Ease.inOutCubic(Ease.clamp((u - 0.45) / 1.3))
            let c = lerp(home, target, k)
            return Pose(tips: twoTips(c, spread: spread(for: r0)), pressed: pressed, alpha: alpha,
                        ghost: (c, r0), hold: nil)

        case .resize:
            // 広げて大きく → 狭めて小さく
            let grow = Ease.inOutCubic(Ease.clamp((u - 0.45) / 0.9))
            let shrink = Ease.inOutCubic(Ease.clamp((u - 1.65) / 0.9))
            let r = GameEngine.initialMalletRadius
                + (GameEngine.maxMalletRadius - GameEngine.initialMalletRadius) * CGFloat(grow)
                - (GameEngine.maxMalletRadius - GameEngine.minMalletRadius) * CGFloat(shrink)
            return Pose(tips: twoTips(home, spread: spread(for: r)), pressed: pressed, alpha: alpha,
                        ghost: (home, r), hold: nil)

        case .shoot:
            let puck = engine.snapshot.puck
            guard puck.y > 0 else { return nil }
            // 2 段目は、先に狭めて小さくしてから打つ
            let shrink = smash ? Ease.inOutCubic(Ease.clamp((u - 0.4) / 0.5)) : 0
            let r = r0 + (GameEngine.minMalletRadius - r0) * CGFloat(shrink)
            // 当てる速さは関係ないので、ゆっくり一定の速さで近づいて、そっと当てる
            let begin = smash ? 1.0 : 0.5
            let go = Ease.clamp((u - begin) / 1.6)
            let dx = puck.x - home.x, dy = puck.y - home.y, d = max(hypot(dx, dy), 1)
            let touch = CGPoint(x: puck.x - dx / d * (r + GameEngine.puckRadius), y: puck.y - dy / d * (r + GameEngine.puckRadius))
            let c = lerp(home, touch, go)
            return Pose(tips: twoTips(c, spread: spread(for: r)), pressed: pressed, alpha: alpha,
                        ghost: (c, r), hold: nil)

        case .defend:
            // ゴールの前へ動きながら広げて大きく
            let guardPoint = CGPoint(x: Board.center.x, y: 960)
            let k = Ease.inOutCubic(Ease.clamp((u - 0.45) / 1.1))
            let c = lerp(home, guardPoint, k)
            let r = r0 + (GameEngine.maxMalletRadius - r0) * CGFloat(k)
            return Pose(tips: twoTips(c, spread: spread(for: r)), pressed: pressed, alpha: alpha,
                        ghost: (c, r), hold: nil)

        case .pause:
            let button = PauseButtonPosition.bottom
            let hold = Ease.clamp((u - 0.45) / 0.9)
            return Pose(tips: [CGPoint(x: button.x + 4, y: button.y + 2)], pressed: pressed, alpha: alpha,
                        ghost: nil, hold: pressed ? hold : 0)

        case .rules, .finish:
            return nil
        }
    }

    // MARK: 描く

    private func draw(_ pose: Pose, time: Double, in context: inout GraphicsContext) {
        let alpha = pose.alpha
        guard alpha > 0 else { return }

        // マレットの影（どこへ動くか・どの大きさになるか）
        if let ghost = pose.ghost {
            let p = space.point(ghost.0), rr = space.length(ghost.1)
            let circle = Path(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2))
            context.fill(circle, with: .color(Palette.blueLight.opacity(0.22 * alpha)))
            context.stroke(circle, with: .color(Palette.blueLight.opacity(0.8 * alpha)),
                           style: StrokeStyle(lineWidth: space.length(3), dash: [space.length(8), space.length(6)]))
        }

        // 長押しの輪（中断ボタンのまわりが満ちていく）
        if let hold = pose.hold, hold > 0 {
            let p = space.point(PauseButtonPosition.bottom), rr = space.length(PauseCircleButton.diameter / 2 + 8)
            var arc = Path()
            arc.addArc(center: p, radius: rr, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * hold), clockwise: false)
            context.stroke(arc, with: .color(Palette.blueLight.opacity(alpha)),
                           style: StrokeStyle(lineWidth: space.length(8), lineCap: .round))
        }

        HandArt.draw(tips: pose.tips, pressed: pose.pressed, alpha: alpha, space: space, in: &context)

        // 触れているところ：指先のまわりに青い波紋
        if pose.pressed {
            for tip in pose.tips {
                let a = space.point(tip)
                for n in 0..<2 {
                    let k = (time * 1.4 + Double(n) * 0.5).truncatingRemainder(dividingBy: 1)
                    let rr = space.length(18 + 26 * CGFloat(k))
                    context.stroke(Path(ellipseIn: CGRect(x: a.x - rr, y: a.y - rr, width: rr * 2, height: rr * 2)),
                                   with: .color(Palette.blueLight.opacity(0.85 * (1 - k) * alpha)), lineWidth: space.length(3.5))
                }
            }
        }
    }
}

/// 上から見た右手のイラスト（画像生成 AI で描いた絵を切り分けたもの。Resources/Images の hand_*.png）。
/// 2 本指は手のひら・人差し指・中指の 3 枚を重ね、指先の間隔に合わせて 2 本の指を付け根で外・内へ回す
/// （手全体は、2 本の指先を結ぶ向きに合わせて回す）。1 本指は人差し指だけ伸ばした 1 枚。
/// 触れていないときは少し大きく浮かせ、影を右下へ離す
private enum HandArt {
    private static func load(_ name: String) -> UIImage? {
        Bundle.main.path(forResource: name, ofType: "png").flatMap { UIImage(contentsOfFile: $0) }
    }
    static let base = load("hand_v_base")
    static let index = load("hand_v_index")
    static let middle = load("hand_v_middle")
    static let one = load("hand_one")

    /// 絵の大きさ（4 枚とも同じ。ピクセル）
    static let size = CGSize(width: 525, height: 780)
    // 絵の中の位置（ピクセル）：指先は爪の真ん中、回す中心は指の付け根
    static let indexTip = CGPoint(x: 138, y: 72)
    static let middleTip = CGPoint(x: 361, y: 58)
    static let indexPivot = CGPoint(x: 182, y: 350)
    static let middlePivot = CGPoint(x: 298, y: 342)
    static let oneTip = CGPoint(x: 196, y: 58)
    /// 絵の 1 ピクセルが盤面のいくつか（ふつうの大きさのマレットの指先の間隔 72 が、絵の指先の間隔 223 になる）
    static let unitsPerPixel: CGFloat = 0.322
    /// 1 本指の手の傾き（反時計回り。手首が右下へ）
    static let oneAngle: CGFloat = -12 * .pi / 180

    private static func rotate(_ p: CGPoint, around c: CGPoint, by angle: CGFloat) -> CGPoint {
        let dx = p.x - c.x, dy = p.y - c.y
        return CGPoint(x: c.x + dx * cos(angle) - dy * sin(angle), y: c.y + dx * sin(angle) + dy * cos(angle))
    }

    /// 2 本の指を外へ turn（ラジアン）回したときの指先
    private static func tips(turn: CGFloat) -> (CGPoint, CGPoint) {
        (rotate(indexTip, around: indexPivot, by: -turn), rotate(middleTip, around: middlePivot, by: turn))
    }

    /// 指先の間隔（ピクセル）がこの長さになる、指の回し具合（二分法）
    private static func turn(forDistance distance: CGFloat) -> CGFloat {
        var lo: CGFloat = -0.35, hi: CGFloat = 0.75
        for _ in 0..<24 {
            let m = (lo + hi) / 2
            let (a, b) = tips(turn: m)
            if hypot(b.x - a.x, b.y - a.y) < distance { lo = m } else { hi = m }
        }
        return (lo + hi) / 2
    }

    /// tips：盤面座標の指先（2 本なら左が人差し指・右が中指、1 本なら人差し指）
    static func draw(tips board: [CGPoint], pressed: Bool, alpha: Double, space: BoardSpace, in context: inout GraphicsContext) {
        guard let first = board.first else { return }
        let scale = space.length(unitsPerPixel) * (pressed ? 1 : 1.05)
        let rect = CGRect(origin: .zero, size: size)

        context.drawLayer { shadowed in
            shadowed.opacity = alpha
            // 触れているときは影を指のすぐ下に、浮かせているときは右下へ離す
            shadowed.addFilter(.shadow(color: .black.opacity(pressed ? 0.3 : 0.2),
                                       radius: space.length(pressed ? 5 : 14),
                                       x: space.length(pressed ? 3 : 14), y: space.length(pressed ? 5 : 22)))
            shadowed.drawLayer { hand in
                if board.count >= 2, let base, let index, let middle {
                    let a = board[0], b = board[1]
                    let spread = turn(forDistance: hypot(b.x - a.x, b.y - a.y) / unitsPerPixel)
                    let (ti, tm) = tips(turn: spread)
                    let angle = atan2(b.y - a.y, b.x - a.x) - atan2(tm.y - ti.y, tm.x - ti.x)
                    let anchor = space.point((a.x + b.x) / 2, (a.y + b.y) / 2)
                    hand.translateBy(x: anchor.x, y: anchor.y)
                    hand.rotate(by: .radians(Double(angle)))
                    hand.scaleBy(x: scale, y: scale)
                    hand.translateBy(x: -(ti.x + tm.x) / 2, y: -(ti.y + tm.y) / 2)
                    hand.draw(Image(uiImage: base), in: rect)
                    for (image, pivot, sign) in [(index, indexPivot, CGFloat(-1)), (middle, middlePivot, CGFloat(1))] {
                        var finger = hand
                        finger.translateBy(x: pivot.x, y: pivot.y)
                        finger.rotate(by: .radians(Double(spread * sign)))
                        finger.translateBy(x: -pivot.x, y: -pivot.y)
                        finger.draw(Image(uiImage: image), in: rect)
                    }
                } else if let one {
                    let anchor = space.point(first)
                    hand.translateBy(x: anchor.x, y: anchor.y)
                    hand.rotate(by: .radians(Double(oneAngle)))
                    hand.scaleBy(x: scale, y: scale)
                    hand.translateBy(x: -oneTip.x, y: -oneTip.y)
                    hand.draw(Image(uiImage: one), in: rect)
                }
            }
        }
    }
}

// MARK: - 一言・打った球の速さ・CLEAR

private struct ToastView: View {
    let toast: (text: String, at: Date)?
    let space: BoardSpace

    var body: some View {
        TimelineView(.animation) { timeline in
            if let toast {
                let t = timeline.date.timeIntervalSince(toast.at)
                let a = Ease.clamp(t / 0.12) * (1 - Ease.clamp((t - 1.0) / 0.3))
                Text(toast.text)
                    .font(Font(AppFont.japanese(size: space.length(34)) as CTFont))
                    .foregroundStyle(.white)
                    .padding(.horizontal, space.length(30))
                    .padding(.vertical, space.length(14))
                    .background(Capsule().fill(.black.opacity(0.75)))
                    .scaleEffect(0.9 + 0.1 * Ease.outBack(Ease.clamp(t / 0.25)))
                    .opacity(a)
            }
        }
        .allowsHitTesting(false)
    }
}

/// 見る番の札：目のマークと WATCH・「お手本を見てね」、下にお手本の残りの細い棒。
/// やる番のヒントのときは HINT・「指を置くと始められます」（棒なし）
private struct WatchBanner: View {
    let hint: Bool
    let startedAt: Date
    /// 見る番の長さ（棒が満ちるまで）
    let duration: Double
    let space: BoardSpace

    var body: some View {
        TimelineView(.animation) { timeline in
            let k = Ease.clamp(timeline.date.timeIntervalSince(startedAt) / duration)
            VStack(spacing: space.length(8)) {
                HStack(spacing: space.length(12)) {
                    // マークは青い丸い枠で囲む
                    Image(systemName: hint ? "hand.point.up.left.fill" : "eye.fill")
                        .font(.system(size: space.length(19), weight: .bold))
                        .foregroundStyle(Palette.blueLight)
                        .frame(width: space.length(44), height: space.length(44))
                        .overlay(Circle().strokeBorder(Palette.blueLight, lineWidth: space.length(3)))
                    CenteredText(text: hint ? "HINT" : "WATCH", font: AppFont.teko(size: space.length(40), weight: 700), color: .white)
                        .fixedSize()
                    Text(hint ? "指を置くと始められます" : "お手本を見てね")
                        .font(Font(AppFont.japanese(size: space.length(22)) as CTFont))
                        .foregroundStyle(.white)
                        .fixedSize()
                }
                if !hint {
                    Capsule().fill(Color(hex: 0x4A4A4A))
                        .frame(width: space.length(300), height: space.length(6))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Palette.blueLight)
                                .frame(width: space.length(300) * CGFloat(k), height: space.length(6))
                        }
                }
            }
            .padding(.horizontal, space.length(28))
            .padding(.vertical, space.length(12))
            .background(RoundedRectangle(cornerRadius: space.length(26)).fill(.black.opacity(0.8)))
        }
        .allowsHitTesting(false)
    }
}

/// やる番になった合図：「YOUR TURN!」と「やってみよう！」がはずんで出て、1.4 秒で消える
private struct YourTurnBanner: View {
    let at: Date
    let space: BoardSpace

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(at)
            if t < 1.5 {
                VStack(spacing: 0) {
                    CenteredText(text: "YOUR TURN!", font: AppFont.teko(size: space.length(96), weight: 700), color: .white)
                        .fixedSize()
                    Text("やってみよう！")
                        .font(Font(AppFont.japanese(size: space.length(28)) as CTFont))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, space.length(62))
                .padding(.top, space.length(22))
                .padding(.bottom, space.length(28))
                .background(RoundedRectangle(cornerRadius: space.length(34)).fill(Palette.blueDark)
                    .shadow(color: .black.opacity(0.5), radius: space.length(12)))
                .overlay(RoundedRectangle(cornerRadius: space.length(34)).strokeBorder(.black, lineWidth: space.length(8)))
                .scaleEffect(1.4 - 0.4 * Ease.outBack(Ease.clamp(t / 0.3)))
                .opacity(Ease.clamp(t / 0.08) * (1 - Ease.clamp((t - 1.2) / 0.25)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// 打った球の速さ（SLOW・NORMAL・FAST）と、なぜその速さかの一言。打った場所の横に出て、少し浮いて消える
private struct HitTagView: View {
    let tag: TutorialController.HitTag?
    let space: BoardSpace

    var body: some View {
        TimelineView(.animation) { timeline in
            if let tag {
                let t = timeline.date.timeIntervalSince(tag.at)
                if t < 1.6 {
                    let a = Ease.clamp(t / 0.1) * (1 - Ease.clamp((t - 1.3) / 0.3))
                    let side: CGFloat = tag.point.x < Board.center.x ? 150 : -150
                    VStack(spacing: space.length(2)) {
                        CenteredText(text: word(tag.level), font: AppFont.teko(size: space.length(48), weight: 700),
                                     color: color(tag.level))
                            .fixedSize()
                        Text(note(tag.level))
                            .font(Font(AppFont.japanese(size: space.length(18)) as CTFont))
                            .foregroundStyle(.white)
                            .fixedSize()
                    }
                    .padding(.horizontal, space.length(20))
                    .padding(.vertical, space.length(8))
                    .background(RoundedRectangle(cornerRadius: space.length(18)).fill(.black.opacity(0.82)))
                    .scaleEffect(0.7 + 0.3 * Ease.outBack(Ease.clamp(t / 0.25)))
                    .opacity(a)
                    .position(space.point(tag.point.x + side, tag.point.y - 30 * CGFloat(Ease.outCubic(Ease.clamp(t / 1.2)))))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func word(_ level: TutorialController.HitTag.Level) -> String {
        switch level {
        case .slow: return "SLOW"
        case .normal: return "NORMAL"
        case .fast: return "FAST!"
        }
    }

    private func note(_ level: TutorialController.HitTag.Level) -> String {
        switch level {
        case .slow: return "大きいマレット → ゆっくり"
        case .normal: return "ふつうの大きさ → ふつうの速さ"
        case .fast: return "小さいマレット → 速い！"
        }
    }

    private func color(_ level: TutorialController.HitTag.Level) -> Color {
        switch level {
        case .slow: return Palette.blueLight
        case .normal: return .white
        case .fast: return Color(hex: 0xFF5A5A)
        }
    }
}

/// できたときの印：青い札に、白い丸の中でチェックが描かれていく印と CLEAR!
private struct ClearStamp: View {
    let at: Date
    let space: BoardSpace

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(at)
            let k = Ease.clamp(t / 0.3)
            HStack(spacing: space.length(18)) {
                ZStack {
                    Circle().fill(.white)
                    CheckShape()
                        .trim(from: 0, to: Ease.outCubic(Ease.clamp((t - 0.15) / 0.25)))
                        .stroke(Palette.blueDark, style: StrokeStyle(lineWidth: space.length(11), lineCap: .round, lineJoin: .round))
                        .padding(space.length(20))
                }
                .frame(width: space.length(88), height: space.length(88))
                CenteredText(text: "CLEAR!", font: AppFont.teko(size: space.length(110), weight: 700), color: .white)
                    .fixedSize()
            }
            .padding(.leading, space.length(30))
            .padding(.trailing, space.length(58))
            .padding(.vertical, space.length(18))
            .background(Capsule().fill(Palette.blueDark).shadow(color: .black.opacity(0.5), radius: space.length(12)))
            .overlay(Capsule().strokeBorder(.black, lineWidth: space.length(8)))
            .scaleEffect(1.6 - 0.6 * Ease.outBack(k))
            .opacity(Ease.clamp(t / 0.08) * (1 - Ease.clamp((t - TutorialController.clearHold + 0.25) / 0.2)))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 札（中断・ルール・終わり）

/// 黒い札：見出しの帯（赤が左から、青が右から）と中身
private struct TutorialPanel<Content: View>: View {
    let title: String
    let size: CGSize
    let space: BoardSpace
    @ViewBuilder let content: () -> Content

    @State private var shown = false

    var body: some View {
        let w = size.width
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: space.length(44)).fill(.black)
                .shadow(color: .black.opacity(0.7), radius: space.length(18))
            RoundedRectangle(cornerRadius: space.length(34)).fill(Color(hex: 0x262626))
                .padding(space.length(10))
            ZStack {
                PolygonShape(points: [pt(10, 40), pt(w / 2 + 70, 40), pt(w / 2 + 10, 140), pt(10, 140)])
                    .fill(Palette.redDark)
                    .offset(x: shown ? 0 : -space.length(w))
                PolygonShape(points: [pt(w / 2 - 10, 40), pt(w - 10, 40), pt(w - 10, 140), pt(w / 2 - 70, 140)])
                    .fill(Palette.blueDark)
                    .offset(x: shown ? 0 : space.length(w))
                CenteredText(text: title, font: AppFont.teko(size: space.length(104), weight: 700), color: .white)
                    .fixedSize()
                    .shadow(color: .black.opacity(0.6), radius: space.length(4), x: space.length(3), y: space.length(3))
                    .position(pt(w / 2, 90))
            }
            .frame(width: space.length(w), height: space.length(size.height), alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: space.length(34)).inset(by: space.length(10)))

            content()
                .padding(.top, space.length(170))
        }
        .frame(width: space.length(w), height: space.length(size.height))
        .scaleEffect(shown ? 1 : 0.94)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { shown = true } }
    }

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: space.length(x), y: space.length(y))
    }
}

private func panelText(_ text: String, size: CGFloat, color: Color = .white, space: BoardSpace) -> some View {
    Text(text)
        .font(Font(AppFont.japanese(size: space.length(size)) as CTFont))
        .foregroundStyle(color)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
}

private struct PracticePauseCard: View {
    let space: BoardSpace
    let onResume: () -> Void

    var body: some View {
        TutorialPanel(title: "PAUSE", size: CGSize(width: 820, height: 520), space: space) {
            VStack(spacing: space.length(26)) {
                panelText("試合を中断すると、この画面が出ます", size: 30, space: space)
                panelText("実際の試合では、得点とルールも出ます。\nRESUME で閉じると 3・2・1 のあと続きから（その間にマレットを置き直せる）",
                          size: 22, color: Color(hex: 0xB5B5B5), space: space)
                    .frame(width: space.length(700))
                BigCapsuleButton(title: "RESUME", left: Palette.redDark, right: Palette.blueDark, space: space,
                                 action: onResume)
                    .padding(.top, space.length(8))
            }
        }
    }
}

private struct RulesCard: View {
    let space: BoardSpace
    let onNext: () -> Void

    var body: some View {
        // 中身（見出しの下 170 ＋ 3 行 ＋ 注記 ＋ NEXT）が 760 ではぎりぎりなので、NEXT の下に少し余白をとる
        TutorialPanel(title: "RULES", size: CGSize(width: 820, height: 800), space: space) {
            VStack(spacing: space.length(20)) {
                row("POINTS", "先取点", "5・7・10 点のどれかを先に取ったら勝ち")
                // 2 行になるものは、語の途中で切れないよう区切りの位置を決めておく
                row("TIME", "時間制", "0:30・1:00・1:30。時間切れで同点なら\n延長戦（次の 1 点で勝ち）")
                row("DEUCE", "デュース", "先取点で ON にすると、\nあと 1 点同士から 2 点差がつくまで続く")
                panelText("ルールは HOME の設定の段で選べます", size: 22, color: Color(hex: 0xB5B5B5), space: space)
                    .padding(.top, space.length(4))
                BigCapsuleButton(title: "NEXT", left: Palette.redDark, right: Palette.blueDark, space: space,
                                 action: onNext)
                    .padding(.top, space.length(6))
            }
        }
    }

    private func row(_ title: String, _ name: String, _ text: String) -> some View {
        HStack(alignment: .center, spacing: space.length(24)) {
            VStack(spacing: 0) {
                CenteredText(text: title, font: AppFont.teko(size: space.length(50), weight: 700), color: .white)
                    .fixedSize()
                panelText(name, size: 18, color: Color(hex: 0xB5B5B5), space: space)
            }
            .frame(width: space.length(170))
            Text(text)
                .font(Font(AppFont.japanese(size: space.length(24)) as CTFont))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: space.length(500), alignment: .leading)
        }
        .padding(.vertical, space.length(10))
        .frame(width: space.length(740))
        .background(RoundedRectangle(cornerRadius: space.length(20)).fill(Color(hex: 0x333333)))
    }
}

private struct FinishCard: View {
    let space: BoardSpace
    let onHome: () -> Void
    let onAgain: () -> Void

    var body: some View {
        TutorialPanel(title: "NICE!", size: CGSize(width: 820, height: 560), space: space) {
            VStack(spacing: space.length(22)) {
                panelText("おつかれさま！ 遊び方はこれでばっちり", size: 32, space: space)
                panelText("HOME で名前を入れて、CPU か友だちと対戦しよう", size: 22, color: Color(hex: 0xB5B5B5), space: space)
                BigCapsuleButton(title: "HOME", left: Palette.redDark, right: Palette.blueDark, space: space,
                                 action: onHome)
                    .padding(.top, space.length(10))
                Button(action: onAgain) {
                    Text("もう一度")
                        .font(Font(AppFont.japanese(size: space.length(24)) as CTFont))
                        .foregroundStyle(.white)
                        .frame(width: space.length(220), height: space.length(56))
                        .background(Capsule().fill(Color(hex: 0x4A4A4A)))
                }
                .buttonStyle(PressScaleButtonStyle())
            }
        }
    }
}
