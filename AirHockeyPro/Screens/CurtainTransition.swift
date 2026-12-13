import SwiftUI

/// 画面の切り替え（iOS 版で追加）：赤（上半分）が左から、青（下半分）が右から斜めの帯で差し込んで画面を覆い、
/// 覆いきったところで画面を替えて、そのまま反対側へ抜けていく。
/// 帯の作りは結果画面などの帯（SlantedBand）と同じ：黒い縁、上側の光沢、名前プレートのストライプと同じ傾き
enum Curtain {
    /// 全体の長さ（秒）
    static let length = 0.5
    /// 画面を替える時刻（帯が画面を覆っている間）
    static let swapTime = 0.25
    /// 差し込みが終わる時刻と、抜け始める時刻
    static let inEnd = 0.22
    static let outStart = 0.28
    /// 青は赤より少し遅れる
    static let blueDelay = 0.03
}

/// 切り替えの帯。start からの経過時間で描く。帯が出ている間は下の画面を押せないようにする
struct CurtainOverlay: View {
    let start: Date

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                draw(in: &context, size: size, t: t)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityHidden(true)
    }

    /// 帯の位置：-1（画面の外）→ 0（画面を覆う）→ +1（反対側の外）
    private static func position(_ t: Double) -> Double {
        if t < Curtain.inEnd { return -1 + Ease.outCubic(Ease.clamp(t / Curtain.inEnd)) }
        if t < Curtain.outStart { return 0 }
        let outLength = Curtain.length - Curtain.outStart - Curtain.blueDelay
        return Ease.inCubic(Ease.clamp((t - Curtain.outStart) / outLength))
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, t: Double) {
        guard t > 0, t < Curtain.length else { return }
        band(in: &context, size: size, top: true, position: Self.position(t), color: Palette.redDark)
        band(in: &context, size: size, top: false, position: Self.position(t - Curtain.blueDelay), color: Palette.blueDark)
    }

    /// 平行四辺形の帯（上ほど右へずれる）。赤は左から右へ、青は右から左へ動く。position = 0 で画面の半分をすき間なく覆う
    private func band(in context: inout GraphicsContext, size: CGSize, top: Bool, position: Double, color: Color) {
        let width = size.width, height = size.height
        let scale = min(width / 900, height / 1300)
        let rim = 10 * scale
        let shear = height / 2 * ArenaBackground.slant
        let travel = width + shear + rim * 2
        let offset = (top ? 1 : -1) * CGFloat(position) * travel
        let y1 = top ? 0 : height / 2
        let y2 = top ? height / 2 : height
        func shift(_ y: CGFloat) -> CGFloat { shear * (y2 - y) / (height / 2) }
        func quad(left: CGFloat, right: CGFloat, top yTop: CGFloat, bottom yBottom: CGFloat) -> Path {
            Path { p in
                p.move(to: CGPoint(x: -shear + shift(yTop) + offset + left, y: yTop))
                p.addLine(to: CGPoint(x: width + shift(yTop) + offset + rim - right, y: yTop))
                p.addLine(to: CGPoint(x: width + shift(yBottom) + offset + rim - right, y: yBottom))
                p.addLine(to: CGPoint(x: -shear + shift(yBottom) + offset + left, y: yBottom))
                p.closeSubpath()
            }
        }
        // 黒い縁（2 本の帯が接する真ん中にも細い黒い線）
        context.fill(quad(left: 0, right: 0, top: y1, bottom: y2), with: .color(.black))
        let edge = 6 * scale
        let inner = quad(left: rim, right: rim, top: top ? y1 : y1 + edge, bottom: top ? y2 - edge : y2)
        context.drawLayer { layer in
            layer.clip(to: inner)
            layer.fill(Path(CGRect(x: 0, y: y1, width: width, height: y2 - y1)), with: .color(color))
            // 上側の光沢
            layer.fill(Path(CGRect(x: 0, y: y1, width: width, height: (y2 - y1) * 0.42)), with: .color(.white.opacity(0.12)))
        }
    }
}
