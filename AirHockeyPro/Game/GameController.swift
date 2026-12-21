import CoreGraphics
import Foundation
import QuartzCore

/// ゲームの進行状態を SwiftUI と GameView の間で共有する
final class GameController: ObservableObject {
    /// 画面中央に大きく出す知らせ
    enum Banner: Equatable {
        case goal(player1Scored: Bool)
        case suddenDeath
        case timeUp
        /// 先取点の試合で、あと 1 点になった側（両方なら両方 true）
        case matchPoint(red: Bool, blue: Bool)
    }

    /// GOAL! などの知らせ・スロー再生の表示に使う状態。毎フレーム変わるので、
    /// 表示（CalloutOverlay）だけが見る別のオブジェクトに分けている。一時停止中は進まない
    final class CalloutClock: ObservableObject {
        /// いま出している知らせと、出してからの秒数
        @Published fileprivate(set) var banner: Banner?
        @Published fileprivate(set) var elapsed: Double = 0
        /// 知らせを出しておく長さ（.infinity なら画面が変わるまで出したまま）
        fileprivate(set) var duration: Double = .infinity
        /// スロー再生中だけ値が入る
        @Published fileprivate(set) var replay: Replay?
    }

    struct Replay: Equatable {
        /// 再生の進み具合（0〜1）
        var progress: Double
        var player1Scored: Bool
    }

    /// 試合開始のカウントダウン（3・2・1 → GO!）の経過秒数。カウントダウン中だけ値が入る。
    /// 毎フレーム変わるので、カウントダウンの表示だけが見る別のオブジェクトに分けている
    final class CountdownClock: ObservableObject {
        @Published fileprivate(set) var elapsed: Double? = 0
    }

    /// 中断から再開するときの 3・2・1 の経過秒数（数えている間だけ値が入る）。毎フレーム変わるので表示用に分けている
    final class ResumeClock: ObservableObject {
        @Published fileprivate(set) var elapsed: Double?
        /// 止めたときのパックの位置（光らせて目に入れる）
        fileprivate(set) var puck: CGPoint = Board.center
    }

    /// 上（赤・プレイヤー1）と下（青・プレイヤー2）
    enum Side { case top, bottom }

    private enum Phase {
        case ready
        case countdown  // 試合開始のカウントダウン中（マレットだけ動かせる）
        case playing
        case goal       // ゴール後の演出中（GOAL! → スロー再生）
        case finished
    }

    @Published private(set) var score1 = 0
    @Published private(set) var score2 = 0
    @Published private(set) var isPaused = false
    /// 中断した側（アプリが裏に回って止まったときは nil）
    @Published private(set) var pausedBy: Side?
    /// 中断を予約している側（パックが自分の陣地で自分のゴールへ向かっている間に押した）
    @Published private(set) var reservedTop = false
    @Published private(set) var reservedBottom = false
    /// 試合が終わった（中断ボタンを薄くする）
    @Published private(set) var isMatchOver = false
    let resumeClock = ResumeClock()
    /// 時間制の残り秒数。先取点の試合なら nil
    @Published private(set) var remainingSeconds: Int?
    @Published private(set) var isSuddenDeath = false
    /// 増えるたびに画面が揺れる。強さは shakeStrength（0〜1）
    @Published private(set) var shakeCount = 0
    @Published private(set) var shakeStrength: CGFloat = 0

    let engine: GameEngine
    /// チュートリアルの練習（相手のマレットはなく、ゴールしても得点・GOAL! の演出・試合の終わりはない）
    let isPractice: Bool

    /// 試合終了時に呼ばれる（スコア1, スコア2）
    var onFinish: ((Int, Int) -> Void)?
    /// 練習でゴールに入った（上のゴールなら true）。パックは止まるので、次のパックはチュートリアルが置く
    var onPracticeGoal: ((_ topGoal: Bool) -> Void)?
    /// 練習でマレットがパックを打った（打ち返した速さ, マレットの半径）
    var onPracticeHit: ((_ speed: CGFloat, _ malletRadius: CGFloat) -> Void)?
    /// 1 フレーム進めたあとに呼ぶ（チュートリアルができたかを見る）
    var onStep: (() -> Void)?

    /// パックが壁・マレットに当たった瞬間（GameView が受け取って、当たった場所に輪を出す）
    struct Impact {
        let point: CGPoint
        /// マレットで打ったなら true、壁で跳ね返ったなら false
        let isMalletHit: Bool
        /// 輪の色：上（赤）なら true、下（青）なら false、まだ誰も打っていなければ nil
        let top: Bool?
        /// 強さ 0〜1（パックが速いほど大きい）
        let strength: CGFloat
    }
    /// まだ画面に出していない衝突
    private var pendingImpacts: [Impact] = []

    /// まだ画面に出していない衝突を受け取る（受け取ったぶんは消える）
    func takeImpacts() -> [Impact] {
        defer { pendingImpacts.removeAll() }
        return pendingImpacts
    }

    private var phase = Phase.ready

    // MARK: ゴール後の演出

    /// GOAL! を見せる時間（盤面はゴールの瞬間で止める）
    static let goalBannerDuration: Double = 1.1
    /// 延長戦の知らせを出しておく時間（出ている間はパックを止める）
    static let suddenDeathBannerDuration: Double = 1.8
    /// MATCH POINT の知らせを出しておく時間（出ている間はパックを中央で止めておく）
    static let matchPointBannerDuration: Double = 1.5
    /// スロー再生するゴール直前の長さ（フレーム数。54 = 0.9 秒）
    static let replayFrameCount = 54
    /// スロー再生の遅さ（2.5 倍の時間をかけて再生）
    static let replaySlowdown: Double = 2.5
    /// 再生し終わってから再開するまでの間（スロー再生の終わりにパックがゴールラインの向こうへ隠れきるのを見せる）
    static let replayHold: Double = 0.45

    // MARK: 試合開始のカウントダウン

    /// 順に出す数字と、1 つを出しておく時間
    static let countdownNumbers = [3, 2, 1]
    static let countdownStep: Double = 1.0
    /// 画面が出てから「3」を出すまでの間（対戦カードの白く埋まった画面から白がほどけて、盤面を目に入れる間）。
    /// この間はカウントダウンの経過時間が負（盤面だけを見せる）
    static let countdownLeadIn: Double = 0.4
    /// GO! を出す時刻（カウントダウン開始から）。同時にパックが中央に現れる
    static var goTime: Double { Double(countdownNumbers.count) * countdownStep }
    /// GO! からパックを送り出すまでの間（GO! の文字が消えきってから動かす）
    static let launchDelay: Double = 0.8

    // MARK: 中断からの再開

    /// 再開の 3・2・1（1 つ 0.5 秒）。最初の数字の前に少し間を置く（再開の音と重ならないように）
    static let resumeNumbers = [3, 2, 1]
    static let resumeStep: Double = 0.5
    static let resumeLeadIn: Double = 0.25
    static var resumeLength: Double { Double(resumeNumbers.count) * resumeStep }

    /// 時間制で「ピッ」と鳴らし始める残り秒数
    static let tickFrom = 5
    /// 時間制で BGM に緊張の層を重ねる残り秒数
    static let tensionFrom = 10

    let countdown = CountdownClock()
    let callout = CalloutClock()
    /// 最初にパックを送り出す向き。カウントダウン中に矢印で知らせる
    let firstServeTowardBottom = Bool.random()

    private(set) var replayFrames: [GameEngine.Snapshot] = []
    private var goalElapsed: Double = 0
    /// 練習でゴールに入った瞬間のパックの位置・1 フレームの動き・時刻（パックが置き直されたら使わない）
    private var practiceSink: (point: CGPoint, step: CGVector, start: CFTimeInterval)?

    /// ゴールの瞬間の 1 フレームぶんの動き（最後の 2 フレームの差）
    private static func lastStep(_ frames: ArraySlice<GameEngine.Snapshot>) -> CGVector {
        guard frames.count >= 2 else { return .zero }
        let a = frames[frames.endIndex - 2].puck, b = frames[frames.endIndex - 1].puck
        return CGVector(dx: b.x - a.x, dy: b.y - a.y)
    }
    /// いま「あと 1 点」の側（MATCH POINT は、新しくあと 1 点になった側が出たときだけ知らせる）
    private var matchPointRed = false
    private var matchPointBlue = false
    /// デュース（あと 1 点同士）に入ったか。入ったら MATCH POINT はもう出さない
    private var hasReachedDeuce = false

    private var goalSequenceDuration: Double {
        Self.goalBannerDuration
            + Double(replayFrames.count) * GameEngine.timeStep * Self.replaySlowdown
            + Self.replayHold
    }

    /// 盤面を進めるか（カウントダウン中はマレットだけ動き、パックは中央で止まっている）
    var isRunning: Bool { (phase == .playing || phase == .countdown) && !isPaused }
    var isInCountdown: Bool { phase == .countdown }
    var isInGoalSequence: Bool { phase == .goal }
    /// 中断から再開する 3・2・1 を数えている（パックと時計は止まったまま、マレットだけ動かせる）
    var isResuming: Bool { resumeClock.elapsed != nil }

    init(cpu: CPUDifficulty? = nil, rules: MatchRules = MatchRules(), practice: Bool = false) {
        engine = GameEngine(cpu: cpu, rules: rules)
        isPractice = practice
        remainingSeconds = engine.remainingSeconds
        if practice {
            engine.removeOpponent()
            engine.removePuck()
        }

        engine.onWallBounce = { [weak self] point, speed in
            SoundPlayer.shared.play(.wallBounce)
            guard let self else { return }
            // 壁の輪：普段の速さ（10）より遅ければ弱く、最高速（25）付近で最も強い
            self.pendingImpacts.append(Impact(point: point, isMalletHit: false,
                                              top: self.engine.snapshot.lastHitTop,
                                              strength: Self.impactStrength(speed)))
        }
        engine.onMalletHit = { [weak self] speed, radius, point, top in
            SoundPlayer.shared.play(Self.hitSound(malletRadius: radius))
            self?.pendingImpacts.append(Impact(point: point, isMalletHit: true, top: top,
                                               strength: Self.impactStrength(speed)))
            if top == false { self?.onPracticeHit?(speed, radius) }
        }
        engine.onGoal = { [weak self] s1, s2, topGoal in
            guard let self else { return }
            if self.isPractice {
                self.practiceSink = (self.engine.snapshot.puck, Self.lastStep(self.engine.recentFrames[...]),
                                     CACurrentMediaTime())
                SoundPlayer.shared.play(.point)
                self.shake(0.4)
                self.engine.clearScores()
                self.onPracticeGoal?(topGoal)
            } else {
                self.handleGoal(score1: s1, score2: s2, player1Scored: !topGoal)
            }
        }
        engine.onClockTick = { [weak self] seconds in
            self?.remainingSeconds = seconds
            // 残り 5 秒から 1 秒ごとに「ピッ」（0 は時間切れの音）
            if (1...Self.tickFrom).contains(seconds) {
                SoundPlayer.shared.play(.tick)
            }
            // 残り 10 秒から曲に緊張の層を重ねる
            if seconds <= Self.tensionFrom {
                BGMPlayer.shared.setTension(true)
            }
        }
        engine.onTimeUp = { [weak self] in
            self?.handleTimeUp()
        }
    }

    /// 練習を始める（カウントダウンなし。パックはチュートリアルが置く）
    func startPractice() {
        guard phase == .ready, isPractice else { return }
        phase = .playing
        countdown.elapsed = nil
    }

    /// 画面が出たら呼ぶ：カウントダウンを始める
    func start() {
        guard phase == .ready else { return }
        phase = .countdown
        countdown.elapsed = -Self.countdownLeadIn
    }

    /// カウントダウン中に GameView から毎フレーム呼ぶ（一時停止中は呼ばない）
    func advanceCountdown(by dt: Double) {
        guard phase == .countdown, let before = countdown.elapsed else { return }
        let now = before + dt
        countdown.elapsed = now

        // 3・2・1・GO! に変わった瞬間に音を鳴らす（経過時間が 0 をまたいだら「3」）
        let count = Self.countdownNumbers.count
        let stepBefore = Int(floor(before / Self.countdownStep))
        let stepNow = Int(floor(now / Self.countdownStep))
        if stepNow > stepBefore && stepNow >= 0 && stepNow <= count {
            SoundPlayer.shared.play(stepNow < count ? .countdown : .go)
            if stepNow == count { BGMPlayer.shared.play(.play, fadeIn: 0.05) }   // GO! で対戦の曲
        }

        if now >= Self.goTime + Self.launchDelay {
            countdown.elapsed = nil
            phase = .playing
            engine.start(towardBottom: firstServeTowardBottom)
        }
    }

    /// 試合中に出る知らせ（MATCH POINT・OVERTIME）が消えきるまで、パックを止めておく。
    /// 知らせの後ろでパックが動くと見落としてミスしやすいので（マレットは動かせる。GOAL! は盤面ごと止まり、TIME UP は試合が終わる）
    var isHoldingForBanner: Bool {
        switch callout.banner {
        case .matchPoint?, .suddenDeath?: return true
        default: return false
        }
    }

    func step() {
        engine.step(puckFrozen: isResuming || isHoldingForBanner)
        if !isResuming {
            pauseIfReservationIsSafe()
        }
        onStep?()
    }

    // MARK: - 中断

    /// 中断できるか（試合が始まる前・終わったあと・中断中は押せない）。
    /// 試合開始のカウントダウン中・ゴールの演出中はパックが止まっているので、すぐ止める
    var canPause: Bool { phase != .ready && phase != .finished && !isPaused }

    func isReserved(_ side: Side) -> Bool { side == .top ? reservedTop : reservedBottom }

    /// 中断ボタンを長押しした。2 人対戦では、パックが自分の陣地にあって自分のゴールへ向かっている間は、
    /// その場では止めずに予約する（相手がいるので、危ない場面で止めて守りを立て直すことはできない）。
    /// 予約中にもう一度長押しすると取り消す。CPU 対戦はいつでもその場で止める
    func requestPause(by side: Side) {
        guard canPause else { return }
        if isReserved(side) {
            setReserved(side, false)
            SoundPlayer.shared.play(.button)
            return
        }
        if !engine.isCPUMatch && !isPractice && phase == .playing && !isResuming && isPuckThreatening(side) {
            setReserved(side, true)
            SoundPlayer.shared.play(.button)
            return
        }
        pause(by: side)
    }

    /// その場で止める（side が nil なら、アプリが裏に回ったとき）
    func pause(by side: Side? = nil) {
        guard canPause else { return }
        isPaused = true
        pausedBy = side
        reservedTop = false
        reservedBottom = false
        // 再開の 3・2・1 の途中で止めたら、次の再開で数え直す
        resumeClock.elapsed = nil
        if side != nil {
            SoundPlayer.shared.play(.pause)
        }
        BGMPlayer.shared.setDucked(true)   // 曲は止めず、小さくする
    }

    /// 中断画面を閉じた。試合中なら、パックを止めたまま 3・2・1 を数えてから動かす（その間にマレットを置き直せる。
    /// 2 人とも同じだけ時間があるので、止めた人だけが得をしない）。
    /// 試合開始のカウントダウン中・ゴールの演出中・チュートリアルの練習は、そのまま続きから
    func resume() {
        guard isPaused else { return }
        isPaused = false
        pausedBy = nil
        SoundPlayer.shared.play(.resume)
        if phase == .playing && !isPractice && !isHoldingForBanner {
            startResumeCountdown()
        } else if phase == .playing && isHoldingForBanner {
            // 知らせが出ている途中なら、ここでは数えない（OVERTIME は知らせが消えたところで 3・2・1 を数える。
            // MATCH POINT は中央のパックを送り出すだけ）
            BGMPlayer.shared.setDucked(false)
        } else {
            BGMPlayer.shared.setDucked(phase == .goal)
        }
    }

    /// 止めてあるパックを光らせて、3・2・1 を数え始める（中断からの再開と、延長戦の知らせのあと）
    private func startResumeCountdown() {
        resumeClock.puck = engine.snapshot.puck
        resumeClock.elapsed = -Self.resumeLeadIn
    }

    /// 再開の 3・2・1 を数えている間に GameView から毎フレーム呼ぶ（中断中は呼ばない）
    func advanceResume(by dt: Double) {
        guard let before = resumeClock.elapsed else { return }
        let now = before + dt
        let count = Self.resumeNumbers.count
        let stepBefore = Int(floor(before / Self.resumeStep))
        let stepNow = Int(floor(now / Self.resumeStep))
        if stepNow > stepBefore && stepNow >= 0 && stepNow < count {
            SoundPlayer.shared.play(.countdown)
        }
        if now >= Self.resumeLength {
            resumeClock.elapsed = nil
            SoundPlayer.shared.play(.go)
            BGMPlayer.shared.setDucked(false)
        } else {
            resumeClock.elapsed = now
        }
    }

    /// パックが side の陣地にあって、side のゴールへ向かっているか
    private func isPuckThreatening(_ side: Side) -> Bool {
        let p = engine.snapshot.puck, v = engine.puckVelocity
        switch side {
        case .top: return p.y < Board.midY && v.dy < 0
        case .bottom: return p.y > Board.midY && v.dy > 0
        }
    }

    private func setReserved(_ side: Side, _ on: Bool) {
        if side == .top { reservedTop = on } else { reservedBottom = on }
    }

    /// 予約した側のピンチが去った（打ち返した・相手の陣地に入った）瞬間に止める
    private func pauseIfReservationIsSafe() {
        guard phase == .playing else { return }
        for side in [Side.top, .bottom] where isReserved(side) && !isPuckThreatening(side) {
            pause(by: side)
            return
        }
    }

    // MARK: - ゴール

    private func handleGoal(score1 s1: Int, score2 s2: Int, player1Scored: Bool) {
        SoundPlayer.shared.play(.point)
        BGMPlayer.shared.setDucked(true)   // GOAL! とスロー再生のあいだは曲を小さく
        score1 = s1
        score2 = s2
        show(.goal(player1Scored: player1Scored), for: Self.goalBannerDuration)
        replayFrames = Array(engine.recentFrames.suffix(Self.replayFrameCount))
        goalElapsed = 0
        phase = .goal
        shake(0.6)
        // 中断を予約していたら、試合が止まったこの瞬間に止める
        if reservedTop || reservedBottom {
            pause(by: reservedBottom ? .bottom : .top)
        }
    }

    /// ゴール演出中に GameView から毎フレーム呼ぶ（一時停止中は呼ばない）
    func advanceGoalSequence(by dt: Double) {
        guard phase == .goal else { return }
        goalElapsed += dt

        if goalElapsed >= Self.goalBannerDuration, !replayFrames.isEmpty,
           case .goal(let player1Scored)? = lastGoalBanner {
            let length = Double(replayFrames.count) * GameEngine.timeStep * Self.replaySlowdown
            let progress = min((goalElapsed - Self.goalBannerDuration) / length, 1)
            callout.replay = Replay(progress: progress, player1Scored: player1Scored)
        }
        if goalElapsed >= goalSequenceDuration {
            finishGoalSequence()
        }
    }

    /// ゴールに入ったパックの、ゴールラインの向こうへの進み方。
    /// ゴールは、パックの縁がゴールラインに届いた瞬間に決まる。その場で消さずに、そのままの勢いでラインの向こうへ進ませ、
    /// ラインの先（ゴールの枠）の下に隠れていくように見せる（GameView がラインで切って描く）。
    /// time はゴールの瞬間からのゲームの時間（スロー再生の終わりでは、ゆっくり進む）。隠れていく最中・あとでなければ nil
    func goalSink(now: CFTimeInterval) -> (time: Double, step: CGVector)? {
        if phase == .goal, !replayFrames.isEmpty {
            let step = Self.lastStep(replayFrames[...])
            if goalElapsed < Self.goalBannerDuration {
                return (goalElapsed, step)
            }
            // スロー再生がゴールの瞬間（最後のフレーム）に着いてから
            let reachLast = Double(replayFrames.count - 1) * GameEngine.timeStep * Self.replaySlowdown
            let t = goalElapsed - Self.goalBannerDuration - reachLast
            return t > 0 ? (t / Self.replaySlowdown, step) : nil
        }
        if isPractice, let sink = practiceSink {
            // パックが置き直されたら（動き出した・別の場所へ移った）おしまい
            guard !engine.isPuckInPlay, engine.snapshot.puck == sink.point else {
                practiceSink = nil
                return nil
            }
            return (now - sink.start, sink.step)
        }
        return nil
    }

    /// ゴール演出中に画面に触れたら、スロー再生を飛ばす
    func skipReplay() {
        guard phase == .goal, goalElapsed > 0.3 else { return }
        goalElapsed = goalSequenceDuration
    }

    /// 表示するフレームまでの盤面（古い順・最後が表示するフレーム）。
    /// ゴール演出中は GOAL! の間はゴールの瞬間、そのあとはスロー再生の位置
    var displayedFrames: ArraySlice<GameEngine.Snapshot> {
        guard phase == .goal, !replayFrames.isEmpty else { return engine.recentFrames[...] }
        let last = replayFrames.count - 1
        let index: Int
        if goalElapsed < Self.goalBannerDuration {
            index = last
        } else {
            let t = (goalElapsed - Self.goalBannerDuration) / (GameEngine.timeStep * Self.replaySlowdown)
            index = min(Int(t), last)
        }
        return replayFrames[...index]
    }

    private func finishGoalSequence() {
        // スロー再生を飛ばしたときに GOAL! が残らないように
        if case .goal? = callout.banner {
            callout.banner = nil
        }
        callout.replay = nil
        replayFrames = []
        if engine.isOver {
            finish(after: 0.3)
        } else {
            BGMPlayer.shared.setDucked(false)
            phase = .playing
            engine.serve()
            announceMatchPointIfNew()
        }
    }

    /// 先取点の試合で、新しく「あと 1 点」になった側が出たら MATCH POINT を知らせる（サーブと同時。知らせが消えるまでパックは中央で待つ）。
    /// デュースありの試合で、あと 1 点同士（デュース）になったら、そこから先は知らせない（同点に戻るたびに出ると目障りなので）
    private func announceMatchPointIfNew() {
        let rules = engine.rules
        guard let target = rules.targetScore, !hasReachedDeuce else { return }
        if rules.deuce && score1 >= target - 1 && score2 >= target - 1 {
            hasReachedDeuce = true
            return
        }
        let red = rules.isDecided(score1: score1 + 1, score2: score2, inSuddenDeath: false)
        let blue = rules.isDecided(score1: score1, score2: score2 + 1, inSuddenDeath: false)
        let isNew = (red && !matchPointRed) || (blue && !matchPointBlue)
        matchPointRed = red
        matchPointBlue = blue
        guard isNew else { return }
        SoundPlayer.shared.play(.matchPoint)
        show(.matchPoint(red: red, blue: blue), for: Self.matchPointBannerDuration)
    }

    // MARK: - 時間切れ

    private func handleTimeUp() {
        SoundPlayer.shared.play(engine.isOver ? .timeUp : .overtime)
        if engine.isOver {
            BGMPlayer.shared.stop(fade: 0.15)
        } else {
            BGMPlayer.shared.setTension(true)   // 延長戦は次の 1 点で決まる
        }
        if engine.isOver {
            show(.timeUp, for: .infinity)
            finish(after: 1.5)
        } else {
            isSuddenDeath = true
            show(.suddenDeath, for: Self.suddenDeathBannerDuration)
        }
    }

    // MARK: - 知らせ

    /// 最後に出したゴールの知らせ（スロー再生の色に使う）
    private var lastGoalBanner: Banner?

    private func show(_ banner: Banner, for duration: Double) {
        if case .goal = banner { lastGoalBanner = banner }
        callout.duration = duration
        callout.elapsed = 0
        callout.banner = banner
    }

    /// GameView から毎フレーム呼ぶ（一時停止中は呼ばない）
    func advanceCallout(by dt: Double) {
        guard callout.banner != nil else { return }
        callout.elapsed += dt
        if callout.elapsed >= callout.duration {
            let ended = callout.banner
            callout.banner = nil
            // 延長戦：時間切れの瞬間の位置で止めておいたパックは、そのままの速さで動き出すので、
            // 中断からの再開と同じく、パックを光らせて 3・2・1 を数えてから動かす
            if ended == .suddenDeath, phase == .playing, !isPractice, resumeClock.elapsed == nil {
                startResumeCountdown()
            }
        }
    }

    // MARK: -

    private func finish(after delay: Double) {
        phase = .finished
        isMatchOver = true
        reservedTop = false
        reservedBottom = false
        resumeClock.elapsed = nil
        BGMPlayer.shared.stop(fade: 0.4)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.onFinish?(self.engine.score1, self.engine.score2)
        }
    }

    /// 衝突の強さ 0〜1。打ち返した速さは大きいマレットで 10、小さいマレットで 25
    static func impactStrength(_ speed: CGFloat) -> CGFloat {
        min(max((speed - 8 * Board.unit) / (17 * Board.unit), 0), 1)
    }

    /// マレットの大きさで打球音を変える：最小・最大・それ以外
    static func hitSound(malletRadius r: CGFloat) -> SoundPlayer.Effect {
        // ピンチの端で止めた大きさを「最小」「最大」とみなす（小数の誤差ぶんの余裕）
        let tolerance = 0.5 * Board.unit
        if r <= GameEngine.minMalletRadius + tolerance { return .smallMalletHit }
        if r >= GameEngine.maxMalletRadius - tolerance { return .bigMalletHit }
        return .middleMalletHit
    }

    private func shake(_ strength: CGFloat) {
        shakeStrength = strength
        shakeCount += 1
    }
}
