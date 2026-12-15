import SwiftUI

// 対戦画面の表示部品（得点・名前・中断ボタン）。寸法は盤面座標（900 x 1300）。

// MARK: - 得点表示（左側の縦長カプセル。上が赤＝プレイヤー1、下が青＝プレイヤー2）
// 赤と青の間に、時間制なら残り時間（COUNTDOWN）、先取点の試合なら何点先取か（POINTS）を出す。
//
// 本物の電光の得点板のように動かす：
// - 得点が入ると、セグメントが一瞬ばらばらに点き → 新しい数字が 3 回点滅し、カプセルが弾んで光が引く
// - 残り時間は液晶らしく、古い数字が少し残って消える。コロンは 1 秒ごとに点滅
// - 残り 10 秒からは赤。1 秒ごとに枠が赤く光って数字が弾む。0 になったら点滅
// - 先取点の試合で、どちらかがあと 1 点になったら、その側の得点のカプセルが明るく脈打ち、外側の輪が同じ拍で光り、
//   縁を 2 つの光が回り続ける（数字は点滅させない。どちらもあと 1 点なら両方）

struct ScoreBoard: View {
    /// 得点の間に出す情報
    enum Info: Equatable {
        /// 先取点の試合：何点先取か
        case points(Int)
        /// 時間制：残り秒数。overtime は時間切れ同点からの延長戦
        case countdown(seconds: Int, overtime: Bool)
    }

    /// 先取点の試合で、次の 1 点で勝ちが決まる側（あと 1 点）
    struct MatchPoint: Equatable {
        var red = false
        var blue = false
        static let none = MatchPoint()
    }

    let score1: Int
    let score2: Int
    let info: Info
    let matchPoint: MatchPoint
    let space: BoardSpace

    init(score1: Int, score2: Int, info: Info, matchPoint: MatchPoint = .none, space: BoardSpace) {
        self.score1 = score1
        self.score2 = score2
        self.info = info
        self.matchPoint = matchPoint
        self.space = space
    }

    static let size = CGSize(width: 113, height: 543)
    private static let padding: CGFloat = 11
    private static let spacing: CGFloat = 15
    /// 情報欄の白い枠の幅と、ラベル（POINTS など）の欄の幅
    private static let boxWidth: CGFloat = 62
    private static let labelWidth: CGFloat = size.width - padding * 2 - boxWidth

    /// ラベルの欄（幅 labelWidth、内側の余白の右）の中央から、
    /// カプセルの外側の縁〜白い枠の黒い帯の中央までのずれ
    private static let labelStripCenterOffset: CGFloat = -padding / 2

    // 得点が入った・残り時間が減った時刻（演出の起点）
    @State private var score1ChangedAt = Date.distantPast
    @State private var score2ChangedAt = Date.distantPast
    @State private var tickAt = Date.distantPast
    @State private var previousSeconds: Int?
    /// この時刻まではアニメーションを毎フレーム描く。過ぎたら止めて電池を節約する
    @State private var liveUntil = Date.distantPast
    @State private var wake = false

    /// 情報欄の高さ（残り時間は 4 桁ぶん長い）
    private var infoHeight: CGFloat {
        switch info {
        case .points: return 71
        case .countdown: return 132
        }
    }

    /// 止めずに描き続ける表示（残り 0 の点滅、あと 1 点の脈打ち）
    private var isAlwaysLive: Bool {
        switch info {
        case .points: return matchPoint.red || matchPoint.blue
        case .countdown(let seconds, let overtime): return !overtime && seconds <= 0
        }
    }

    var body: some View {
        let _ = wake
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !isAlwaysLive && Date() >= liveUntil)) { context in
            let now = context.date
            VStack(spacing: space.length(Self.spacing)) {
                ScorePill(score: score1, color: Palette.redDark, glow: Palette.redLight,
                          elapsed: now.timeIntervalSince(score1ChangedAt), reach: matchPoint.red,
                          clock: now.timeIntervalSinceReferenceDate, space: space)
                infoRow(now: now)
                    .frame(height: space.length(infoHeight))
                ScorePill(score: score2, color: Palette.blueDark, glow: Palette.blueLight,
                          elapsed: now.timeIntervalSince(score2ChangedAt), reach: matchPoint.blue,
                          clock: now.timeIntervalSinceReferenceDate, space: space)
            }
            .padding(space.length(Self.padding))
            .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
            .background(Capsule().fill(.black))
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .onChange(of: score1) { _, _ in
            score1ChangedAt = .now
            keepLive(for: ScorePill.duration)
        }
        .onChange(of: score2) { _, _ in
            score2ChangedAt = .now
            keepLive(for: ScorePill.duration)
        }
        .onChange(of: info) { old, new in
            guard case .countdown(let before, _) = old, case .countdown(let now, _) = new,
                  before != now else { return }
            previousSeconds = before
            tickAt = .now
            keepLive(for: 1.05)
        }
    }

    /// しばらく毎フレーム描く。終わったら描き直して TimelineView を止める
    private func keepLive(for seconds: Double) {
        let until = Date.now.addingTimeInterval(seconds)
        guard until > liveUntil else { return }
        liveUntil = until
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.05) { wake.toggle() }
    }

    // MARK: 情報欄（ラベル + 白い枠の数字）

    private func infoRow(now: Date) -> some View {
        HStack(spacing: 0) {
            // 寝かせる前の長さを情報欄の高さに収め、長いラベルは文字を縮める。
            // 位置は黒い縁の外側から白い枠までの黒い帯の中央
            CenteredText(text: label, font: AppFont.teko(size: space.length(30)), color: .white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: space.length(infoHeight - 10), height: space.length(44))
                .rotationEffect(.degrees(-90))
                .frame(width: space.length(Self.labelWidth))
                .offset(x: space.length(Self.labelStripCenterOffset))

            infoBox(now: now)
                .frame(width: space.length(Self.boxWidth))
        }
    }

    private var label: String {
        switch info {
        case .points: return "POINTS"
        case .countdown(_, let overtime): return overtime ? "OVERTIME" : "COUNTDOWN"
        }
    }

    /// 白い枠と、その中の表示。得点と同じく反時計回りに 90° 寝かせる（上の位ほど下）
    @ViewBuilder
    private func infoBox(now: Date) -> some View {
        let shape = RoundedRectangle(cornerRadius: space.length(7))
        let clock = now.timeIntervalSinceReferenceDate
        switch info {
        case .points(let target):
            // あと 1 点の知らせは得点のカプセルの側で出すので、ここは動かさない
            shape
                .fill(.white)
                .overlay {
                    // 得点の 7 セグと見分けやすいよう、先取点は太い文字で出す（白い枠の中央）
                    CenteredText(text: "\(target)", font: AppFont.teko(size: space.length(64), weight: 600))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(width: space.length(62), height: space.length(92))
                        .rotationEffect(.degrees(-90))
                }

        case .countdown(let seconds, let overtime):
            let low = overtime || seconds <= 10
            let zero = !overtime && seconds <= 0
            let dt = now.timeIntervalSince(tickAt)
            // 0 になったら 1 秒に 2 回点滅
            let blinkOn = Int(clock * 4) % 2 == 0
            // 残り 10 秒からは 1 秒ごとに赤く光って弾む
            let flash = low && !zero && dt >= 0 && dt < 0.35 ? 0.55 * (1 - dt / 0.35) : 0
            let pop = low && !zero && dt >= 0 && dt < 0.25 ? 1 + 0.14 * (1 - dt / 0.25) : 1
            shape
                .fill(.white)
                .overlay(shape.fill(Color(hex: 0xFF8A8A)).opacity(zero ? (blinkOn ? 0.35 : 0) : flash))
                .overlay(
                    ClockDigits(seconds: seconds, previous: previousSeconds, overtime: overtime,
                                elapsed: dt, color: low ? Palette.redDark : .black,
                                colonOn: colonOn(low: low, zero: zero, blinkOn: blinkOn, elapsed: dt),
                                visibility: zero ? (blinkOn ? 1 : 0.15) : 1, space: space)
                        .scaleEffect(pop)
                )
        }
    }

    /// コロンの点滅：普段は 1 秒ごと、残り 10 秒からは 0.5 秒ごと。止まっているあいだ（中断中など）は点けたまま
    private func colonOn(low: Bool, zero: Bool, blinkOn: Bool, elapsed dt: Double) -> Bool {
        if zero { return blinkOn }
        guard dt >= 0, dt < 1 else { return true }
        return low ? dt.truncatingRemainder(dividingBy: 0.5) < 0.25 : dt < 0.5
    }

    private var accessibilityText: String {
        let score = "得点 \(score1) 対 \(score2)"
        switch info {
        case .points(let target):
            return "\(score)、\(target) 点先取"
        case .countdown(let seconds, let overtime):
            return overtime ? "\(score)、延長戦" : "\(score)、残り \(seconds) 秒"
        }
    }
}

// MARK: - 得点のカプセル

private struct ScorePill: View {
    let score: Int
    let color: Color
    let glow: Color
    /// 得点が入ってからの秒数
    let elapsed: Double
    /// 先取点の試合で、あと 1 点
    var reach = false
    /// 脈打ちと回る光の時計（秒）
    var clock: Double = 0
    let space: BoardSpace

    /// 得点が入ったときの演出の長さ
    static let duration = 0.9
    /// セグメントがばらばらに点く時間と、そのあと新しい数字が点滅する時間
    private static let scrambleTime = 0.14
    private static let blinkEnd = 0.62

    var body: some View {
        let dt = elapsed
        let live = dt >= 0 && dt < Self.duration
        // あと 1 点：明るさの脈（約 0.83 秒ごと）
        let pulse = 0.5 + 0.5 * sin(clock * .pi * 2.4)
        Capsule()
            .fill(color)
            .overlay(Capsule().fill(glow).opacity(reach ? 0.12 + 0.26 * pulse : 0))
            .overlay(Capsule().fill(.white).opacity(live && dt < 0.5 ? 0.35 * (1 - dt / 0.5) : 0))
            .overlay(digits(dt: dt, live: live))
            .overlay {
                if reach {
                    // 縁を 2 つの光が回る（1.1 秒で 1 周）。
                    // clock は 2001 年からの秒数でとても大きく、そのまま角度にすると描くときの精度（Float）が足りず、
                    // 光が回らずに半分ずつ飛んで見える。1 周の中の位置（0〜1）にしてから角度にする
                    let lap = clock.truncatingRemainder(dividingBy: 1.1) / 1.1
                    Capsule()
                        .inset(by: space.length(3.5))
                        .stroke(Self.chaser(angle: -Double.pi / 2 + lap * 2 * Double.pi),
                                lineWidth: space.length(6))
                        .shadow(color: .white, radius: space.length(5))
                }
            }
            .background {
                if reach {
                    // 外側の輪（得点板の黒い縁の上）が、明るさの脈と同じ拍で光る
                    Capsule()
                        .inset(by: -space.length(4))
                        .stroke(glow, lineWidth: space.length(3))
                        .shadow(color: glow, radius: space.length((8 + 12 * pulse) / 2))
                        .opacity(0.45 + 0.55 * pulse)
                }
            }
            .shadow(color: glow.opacity(live ? 1 : 0), radius: space.length(live ? 20 * (1 - dt / Self.duration) : 0))
            .scaleEffect(scale(dt: dt, live: live))
    }

    /// 縁を回る光：向かい合う 2 か所に、尾を引いた白い光
    private static func chaser(angle: Double) -> AngularGradient {
        let clear = Color.white.opacity(0)
        return AngularGradient(stops: [
            .init(color: clear, location: 0), .init(color: clear, location: 0.28),
            .init(color: .white.opacity(0.9), location: 0.46), .init(color: .white, location: 0.5),
            .init(color: clear, location: 0.5), .init(color: clear, location: 0.78),
            .init(color: .white.opacity(0.9), location: 0.96), .init(color: .white, location: 1),
        ], center: .center, angle: .radians(angle))
    }

    /// 0.14 秒でふくらみ、そのあと揺れながら戻る
    private func scale(dt: Double, live: Bool) -> CGFloat {
        guard live else { return 1 }
        if dt < Self.scrambleTime { return 1 + 0.22 * dt / Self.scrambleTime }
        let u = dt - Self.scrambleTime
        return 1 + 0.22 * exp(-u * 7) * cos(u * 13)
    }

    private func digits(dt: Double, live: Bool) -> some View {
        let clamped = max(0, min(score, 99))
        var tens = SegmentAlpha.of(clamped >= 10 ? clamped / 10 : nil)
        var ones = SegmentAlpha.of(clamped % 10)
        if live && dt < Self.scrambleTime {
            // 0.035 秒ごとに、でたらめなセグメントが点く
            let frame = Int(dt / 0.035)
            tens = (0..<7).map { SegmentAlpha.noise(frame * 7 + $0 + score * 13) > 0.45 ? 1.0 : 0.0 }
            ones = (0..<7).map { SegmentAlpha.noise(frame * 11 + $0 + score * 17) > 0.4 ? 1.0 : 0.0 }
        } else if live && dt < Self.blinkEnd {
            // 0.08 秒点いて 0.08 秒消えるのを 3 回
            if Int((dt - Self.scrambleTime) / 0.08) % 2 == 1 {
                tens = SegmentAlpha.off
                ones = SegmentAlpha.off
            }
        }
        let size = SevenSegmentNumber.digitSize
        return HStack(spacing: space.length(SevenSegmentNumber.digitSpacing)) {
            FadingSegmentDigit(alphas: tens, color: .white, ghost: SevenSegmentDigit.ghostOnColor, glow: .white.opacity(0.6), space: space)
            FadingSegmentDigit(alphas: ones, color: .white, ghost: SevenSegmentDigit.ghostOnColor, glow: .white.opacity(0.6), space: space)
        }
        .frame(width: space.length(size.width * 2 + SevenSegmentNumber.digitSpacing), height: space.length(size.height))
        .rotationEffect(.degrees(-90))
    }
}

// MARK: - 残り時間の 4 桁

private struct ClockDigits: View {
    let seconds: Int
    let previous: Int?
    let overtime: Bool
    /// 秒が変わってからの時間
    let elapsed: Double
    let color: Color
    let colonOn: Bool
    let visibility: Double
    let space: BoardSpace

    /// 寝かせる前の 1 桁の大きさ（盤面座標）
    static let digitSize = CGSize(width: 22.5, height: 41)
    private static let gap: CGFloat = 2.5
    private static let colonWidth: CGFloat = 10

    private static func digits(_ value: Int) -> [Int] {
        let v = max(0, min(value, 99 * 60 + 59))
        let minutes = v / 60, rest = v % 60
        return [minutes / 10, minutes % 10, rest / 10, rest % 10]
    }

    var body: some View {
        let shown = overtime ? 0 : seconds
        let now = Self.digits(shown)
        let before = Self.digits(overtime ? 0 : (previous ?? shown))
        // 液晶らしく、新しい数字は 0.09 秒で濃くなり、古い数字は 0.16 秒かけて消える
        let fadeIn = Ease.clamp(elapsed / 0.09)
        let fadeOut = Ease.clamp(1 - elapsed / 0.16)
        let alphas: [[Double]] = (0..<4).map { i in
            let new = SegmentAlpha.of(now[i])
            guard now[i] != before[i] else { return new }
            let old = SegmentAlpha.of(before[i])
            return (0..<7).map { max(new[$0] * fadeIn, old[$0] * fadeOut) }
        }
        let size = Self.digitSize
        HStack(spacing: space.length(Self.gap)) {
            digit(alphas[0])
            digit(alphas[1])
            VStack(spacing: space.length(12)) {
                Circle()
                Circle()
            }
            .foregroundStyle(colonOn ? color : SevenSegmentDigit.ghostOnWhite)
            .frame(width: space.length(4.5), height: space.length(21))
            .frame(width: space.length(Self.colonWidth))
            digit(alphas[2])
            digit(alphas[3])
        }
        .opacity(visibility)
        .frame(width: space.length(size.width * 4 + Self.colonWidth + Self.gap * 4), height: space.length(size.height))
        .rotationEffect(.degrees(-90))
    }

    private func digit(_ alphas: [Double]) -> some View {
        FadingSegmentDigit(alphas: alphas, color: color, ghost: SevenSegmentDigit.ghostOnWhite, glow: nil, space: space,
                           aspect: Self.digitSize.width / Self.digitSize.height)
            .frame(width: space.length(Self.digitSize.width), height: space.length(Self.digitSize.height))
    }
}

// MARK: - セグメントごとに明るさを変えられる 7 セグ

private enum SegmentAlpha {
    static let off = [Double](repeating: 0, count: 7)

    static func of(_ digit: Int?) -> [Double] {
        let lit = SevenSegmentShape.segments(for: digit)
        return (0..<7).map { lit.contains($0) ? 1 : 0 }
    }

    /// 0〜1 の決まった乱数（同じ入力なら同じ値）
    static func noise(_ n: Int) -> Double {
        let x = sin(Double(n) * 127.1) * 43758.5453
        return x - x.rounded(.down)
    }
}

private struct FadingSegmentDigit: View {
    /// セグメント 0〜6 の明るさ（0〜1）
    let alphas: [Double]
    let color: Color
    /// 消灯中のセグメントの色
    let ghost: Color
    /// LED のにじみ。nil なら無し（液晶）
    let glow: Color?
    let space: BoardSpace
    /// 幅 / 高さ（得点の数字と残り時間の数字で違う）
    var aspect: CGFloat = SevenSegmentNumber.digitSize.width / SevenSegmentNumber.digitSize.height

    var body: some View {
        ZStack {
            SevenSegmentShape(lit: Set(0..<7)).fill(ghost)
            ZStack {
                ForEach(0..<7, id: \.self) { k in
                    SevenSegmentShape(lit: [k]).fill(color).opacity(alphas[k])
                }
            }
            .shadow(color: glow ?? .clear, radius: glow == nil ? 0 : space.length(5))
        }
        .aspectRatio(aspect, contentMode: .fit)
    }
}

// MARK: - 画面の揺れ

/// animatableData が 1 増えるあいだに 1 回、だんだん弱まりながら揺れる
struct ShakeEffect: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let progress = animatableData - animatableData.rounded(.down)
        let decay = 1 - progress
        let x = amount * decay * sin(progress * .pi * 8)
        let y = amount * decay * 0.6 * sin(progress * .pi * 6)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: y))
    }
}

extension View {
    /// 台と一緒に揺らす。台だけでなく、台の枠に載っている名前・得点・中断ボタンなどにも同じものを付けて、ずれずに揺れるようにする。
    /// アニメーションは揺れにだけ付ける（同じ瞬間に変わる得点やボタンの状態まではアニメーションさせない）
    func shakesWithTable(strength: CGFloat, count: Int, space: BoardSpace) -> some View {
        animation(.linear(duration: 0.35)) { content in
            content.modifier(ShakeEffect(amount: space.length(9) * strength, animatableData: CGFloat(count)))
        }
    }
}

/// 2 桁の 7 セグメント数字。消灯中のセグメントもうっすら表示する。
/// デザインに合わせて数字を横向き（反時計回りに 90°）に寝かせ、
/// 十の位を下・一の位を上に並べる。盤面の右側から読む向き。
struct SevenSegmentNumber: View {
    let value: Int
    let space: BoardSpace
    /// 寝かせずに立てて表示する（初期・結果・履歴画面用）
    var upright = false
    /// 1 桁の高さ（立てたときの高さ。盤面座標）
    var height: CGFloat = SevenSegmentNumber.digitSize.height
    var color: Color = .white

    /// 寝かせる前の 1 桁の大きさ（盤面座標）
    static let digitSize = CGSize(width: 29, height: 61)
    static let digitSpacing: CGFloat = 10

    var body: some View {
        let clamped = max(0, min(value, 99))
        let k = height / Self.digitSize.height
        let width = (Self.digitSize.width * 2 + Self.digitSpacing) * k
        HStack(spacing: space.length(Self.digitSpacing * k)) {
            SevenSegmentDigit(digit: clamped >= 10 ? clamped / 10 : nil, color: color)
            SevenSegmentDigit(digit: clamped % 10, color: color)
        }
        .frame(width: space.length(width), height: space.length(height))
        .rotationEffect(.degrees(upright ? 0 : -90))
    }
}

struct SevenSegmentDigit: View {
    /// nil は全消灯
    let digit: Int?
    var color: Color = .white

    /// 消えているセグメントの色。濃いと点いている数字が読みにくいので、うっすら形がわかる程度にする
    /// （色の地・黒い地の上では白をごく薄く、残り時間の白い枠の上では黒をごく薄く）
    static let ghostOnColor = Color.white.opacity(0.06)
    static let ghostOnWhite = Color.black.opacity(0.04)

    var body: some View {
        ZStack {
            SevenSegmentShape(lit: Set(0..<7)).fill(Self.ghostOnColor)
            SevenSegmentShape(lit: SevenSegmentShape.segments(for: digit)).fill(color)
        }
        .aspectRatio(SevenSegmentNumber.digitSize.width / SevenSegmentNumber.digitSize.height,
                     contentMode: .fit)
    }
}

/// セグメント番号: 0=上 1=右上 2=右下 3=下 4=左下 5=左上 6=中央
struct SevenSegmentShape: Shape {
    let lit: Set<Int>

    static func segments(for digit: Int?) -> Set<Int> {
        guard let digit else { return [] }
        switch digit {
        case 0: return [0, 1, 2, 3, 4, 5]
        case 1: return [1, 2]
        case 2: return [0, 1, 6, 4, 3]
        case 3: return [0, 1, 6, 2, 3]
        case 4: return [5, 6, 1, 2]
        case 5: return [0, 5, 6, 2, 3]
        case 6: return [0, 5, 6, 4, 2, 3]
        case 7: return [0, 1, 2]
        case 8: return [0, 1, 2, 3, 4, 5, 6]
        case 9: return [0, 1, 2, 3, 5, 6]
        default: return []
        }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let t = w * 0.17          // セグメントの太さ
        let gap = t * 0.35        // 継ぎ目のすき間
        let r = t / 2

        func bar(_ x: CGFloat, _ y: CGFloat, _ bw: CGFloat, _ bh: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x, y: rect.minY + y, width: bw, height: bh)
        }

        let horizontalWidth = w - 2 * (t / 2 + gap)
        let verticalHeight = h / 2 - t / 2 - 2 * gap
        let rects: [Int: CGRect] = [
            0: bar(t / 2 + gap, 0, horizontalWidth, t),
            6: bar(t / 2 + gap, h / 2 - t / 2, horizontalWidth, t),
            3: bar(t / 2 + gap, h - t, horizontalWidth, t),
            5: bar(0, t / 2 + gap, t, verticalHeight),
            1: bar(w - t, t / 2 + gap, t, verticalHeight),
            4: bar(0, h / 2 + gap, t, verticalHeight),
            2: bar(w - t, h / 2 + gap, t, verticalHeight),
        ]

        var path = Path()
        for index in lit.sorted() {
            if let segment = rects[index] {
                path.addRoundedRect(in: segment, cornerSize: CGSize(width: r, height: r))
            }
        }
        return path
    }
}

// MARK: - 中断ボタン（白い丸に黒い縁と一時停止マーク。内側の輪は自分のチームの色）

/// 中断ボタン。0.4 秒長押しすると中断する（押している間、まわりの輪が自分の色で満ちていく）。
/// 手が当たっただけ・とっさの中断を防ぐため、すぐ離したら「長押しで中断」と出すだけ。
/// 予約中（パックが自分のゴールへ向かっている間に押した）は輪が脈打ち、横に「中断を予約中」と出す。
/// 押せない間（試合が終わったあと・中断中）は薄くする。横の文字は持ち主から読める向き（上の人のボタンは呼ぶ側で 180° 回す）
struct PauseCircleButton: View {
    let space: BoardSpace
    /// 持ち主のチームの色
    let color: Color
    var isEnabled = true
    var isReserved = false
    let action: () -> Void

    static let diameter: CGFloat = 112
    /// 中断するまで押し続ける長さ
    static let holdDuration = 0.4

    @State private var isHolding = false
    @State private var fill: CGFloat = 0
    @State private var didFire = false
    /// 「長押しで中断」を出した時刻
    @State private var hintAt: Date?

    var body: some View {
        let d = space.length(Self.diameter)
        ZStack {
            Circle().fill(.black)
            Circle().fill(.white).padding(space.length(10))
            // 自分の色の細い輪
            Circle().strokeBorder(color, lineWidth: space.length(6)).padding(space.length(10))
            HStack(spacing: space.length(9)) {
                Capsule().fill(.black).frame(width: space.length(10), height: space.length(40))
                Capsule().fill(.black).frame(width: space.length(10), height: space.length(40))
            }
            // 長押しの進み具合
            Circle()
                .trim(from: 0, to: fill)
                .stroke(color, style: StrokeStyle(lineWidth: space.length(10), lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(space.length(5))
        }
        .frame(width: d, height: d)
        .overlay { if isReserved { reservedPulse(d) } }
        .overlay(alignment: .leading) { sideLabel(d) }
        .scaleEffect(isHolding ? PressFeedback.pressedScale : 1)
        .animation(.easeOut(duration: 0.08), value: isHolding)
        .opacity(isEnabled ? 1 : 0.35)
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: Self.holdDuration, maximumDistance: space.length(60)) {
            didFire = true
            action()
        } onPressingChanged: { pressing in
            isHolding = pressing
            if pressing {
                didFire = false
                withAnimation(.linear(duration: Self.holdDuration)) { fill = 1 }
            } else {
                if !didFire {
                    // 1.2 秒だけ出す（消えたら止めて、TimelineView を回し続けない）
                    let shownAt = Date.now
                    hintAt = shownAt
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                        if hintAt == shownAt { hintAt = nil }
                    }
                }
                withAnimation(.easeOut(duration: 0.15)) { fill = 0 }
            }
        }
        .allowsHitTesting(isEnabled)
        .accessibilityElement()
        .accessibilityLabel(isReserved ? "中断を予約中" : "一時停止")
        .accessibilityHint("長押しで中断")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }

    /// 予約中：外側で自分の色の輪が脈打つ
    private func reservedPulse(_ d: CGFloat) -> some View {
        TimelineView(.animation) { context in
            let k = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9
            Circle()
                .stroke(color, lineWidth: space.length(6 * (1 - k) + 1))
                .frame(width: d * (1 + 0.45 * k), height: d * (1 + 0.45 * k))
                .opacity(1 - k)
        }
        .allowsHitTesting(false)
    }

    /// ボタンの右（盤面の内側）に出す短い文字：予約中はずっと、すぐ離したときは 1.2 秒だけ
    @ViewBuilder
    private func sideLabel(_ d: CGFloat) -> some View {
        TimelineView(.animation(paused: hintAt == nil && !isReserved)) { context in
            let hintAge = hintAt.map { context.date.timeIntervalSince($0) } ?? .infinity
            let text = isReserved ? "中断を予約中" : "長押しで中断"
            let alpha = isReserved ? 1 : (hintAge < 1.2 ? Ease.clamp((1.2 - hintAge) / 0.25) : 0)
            Text(text)
                .font(Font(AppFont.japanese(size: space.length(22)) as CTFont))
                .foregroundStyle(.white)
                .fixedSize()
                .padding(.horizontal, space.length(16))
                .padding(.vertical, space.length(8))
                .background(Capsule().fill(.black.opacity(0.75)))
                .overlay(Capsule().strokeBorder(color, lineWidth: space.length(isReserved ? 3 : 0)))
                .opacity(alpha)
                .offset(x: d + space.length(10))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 名前（プレートの白い面に表示）

struct PlayerNameLabel: View {
    let name: String
    let space: BoardSpace

    var body: some View {
        // プレートの白い面の中央にそろえる
        CenteredText(text: name, font: AppFont.teko(size: space.length(55)), color: Palette.nameText)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(width: space.length(290), height: space.length(80))
            .allowsHitTesting(false)
    }
}
