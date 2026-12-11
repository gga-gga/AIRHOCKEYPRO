import SwiftUI

/// 試合開始のカウントダウン（3・2・1 → GO!）の表示。
/// 経過時間（GameController.CountdownClock）だけから描くので、一時停止すると表示も止まる。
///
/// - 3・2・1：盤面を少し暗くし、中央に大きな数字。中央の円のまわりの輪が減っていき、
///   パックを受ける側に矢印が点滅する
/// - GO!：はじけるように出て、衝撃の輪が広がる。暗さは戻り、パックが中央に現れる
struct CountdownOverlay: View {
    @ObservedObject var clock: GameController.CountdownClock
    /// パックを最初に送り出す向き（矢印の向き）
    let serveTowardBottom: Bool
    /// 文字の向き（2 人対戦は得点と同じ横向き、CPU 対戦は 0）
    let rotation: Double
    let space: BoardSpace

    private static let goColor = Color(hex: 0xE8B400)
    private static let dimOpacity = 0.28
    private static let ringRadius: CGFloat = 95

    var body: some View {
        if let t = clock.elapsed {
            content(t)
                .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
                // 白いプレイ面の内側だけに描く
                .mask {
                    RoundedRectangle(cornerRadius: space.length(43))
                        .frame(width: space.length(Board.playRight - Board.playLeft),
                               height: space.length(Board.playBottom - Board.playTop))
                        .position(space.point((Board.playLeft + Board.playRight) / 2,
                                              (Board.playTop + Board.playBottom) / 2))
                }
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func content(_ t: Double) -> some View {
        let goTime = GameController.goTime
        let step = GameController.countdownStep
        let center = space.point(Board.center)

        ZStack(alignment: .topLeading) {
            // 盤面を少し暗くする（GO! で 0.3 秒かけて戻す）
            Color.black
                .opacity(t < goTime ? Self.dimOpacity : Self.dimOpacity * (1 - clamp((t - goTime) / 0.3)))

            if t < goTime {
                let index = min(Int(t / step), GameController.countdownNumbers.count - 1)
                let local = t - Double(index) * step

                // 残り時間の輪（次の数字までに一周ぶん減る）
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.35), lineWidth: space.length(14))
                    Circle()
                        .trim(from: 0, to: 1 - local / step)
                        .stroke(.white, style: StrokeStyle(lineWidth: space.length(14), lineCap: .round))
                        .rotationEffect(.degrees(-90 + rotation))
                }
                .frame(width: space.length(Self.ringRadius * 2), height: space.length(Self.ringRadius * 2))
                .position(center)

                // パックを受ける側を示す矢印（点滅）
                ForEach(0..<2, id: \.self) { k in
                    let d: CGFloat = serveTowardBottom ? 1 : -1
                    Chevron()
                        .fill(.white)
                        .frame(width: space.length(56), height: space.length(34))
                        .rotationEffect(.degrees(serveTowardBottom ? 0 : 180))
                        .position(space.point(Board.center.x, Board.center.y + d * (138 + CGFloat(k) * 34)))
                }
                .opacity(0.5 + 0.5 * sin(t * 9))

                // 数字：大きく飛び出してから少し縮んで止まり、次の数字の直前に消える
                let scale = 0.6 + 0.4 * easeOutBack(clamp(local / 0.22))
                let alpha = clamp(local / 0.08) * (1 - clamp((local - step + 0.12) / 0.12))
                CenteredText(text: "\(GameController.countdownNumbers[index])",
                             font: AppFont.teko(size: space.length(200), weight: 600),
                             color: .white)
                    .fixedSize()
                    .shadow(color: .black.opacity(0.35), radius: space.length(6))
                    .scaleEffect(scale)
                    .opacity(alpha)
                    .rotationEffect(.degrees(rotation))
                    .position(center)
            } else {
                let local = t - goTime

                // 衝撃の輪
                let wave = clamp(local / 0.45)
                if wave < 1 {
                    let r = 40 + 260 * easeOutCubic(wave)
                    Circle()
                        .stroke(Self.goColor, lineWidth: space.length(18 * (1 - wave)))
                        .frame(width: space.length(r * 2), height: space.length(r * 2))
                        .opacity(1 - wave)
                        .position(center)
                }

                // GO!：はじけるように出て、ふくらみながら 0.65 秒で消える
                let alpha = 1 - clamp((local - 0.35) / 0.3)
                if alpha > 0 {
                    CenteredText(text: "GO!",
                                 font: AppFont.teko(size: space.length(200), weight: 600),
                                 color: Self.goColor)
                        .fixedSize()
                        .shadow(color: .black.opacity(0.6), radius: space.length(4),
                                x: space.length(3), y: space.length(3))
                        .scaleEffect(0.5 + 0.7 * easeOutCubic(clamp(local / 0.5)))
                        .opacity(alpha)
                        .rotationEffect(.degrees(rotation))
                        .position(center)
                }
            }
        }
    }

    private func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
    private func easeOutCubic(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private func easeOutBack(_ x: Double) -> Double {
        let c = 1.7
        return 1 + (c + 1) * pow(x - 1, 3) + c * pow(x - 1, 2)
    }
}

/// 下向きの「く」の字の矢印
private struct Chevron: Shape {
    func path(in rect: CGRect) -> Path {
        let thick = rect.height * 0.42
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - thick))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + thick))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + thick))
        p.closeSubpath()
        return p
    }
}
