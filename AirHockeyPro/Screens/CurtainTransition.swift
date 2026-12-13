import SwiftUI

/// 画面の切り替え（iOS 版で追加）：赤（上半分）が左から、青（下半分）が右から斜めの帯で差し込んで画面を覆い、
/// 覆いきったところで画面を替えて、そのまま反対側へ抜けていく。
/// 帯の作りは結果画面などの帯（SlantedBand）と同じ：黒い縁、上側の光沢、名前プレートのストライプと同じ傾き
enum Curtain {
    /// 帯の色
    enum Style {
        /// 赤と青（ふだん）
        case team
        /// 黒を基調にした幕（HOME → 2 人対戦の準備画面。これから対戦が始まる緊張感を出す）。
        /// 上下で黒の濃さを少し変え、2 本が接する側にだけ細い光の線を入れる
        case dark

        var top: Color { self == .team ? Palette.redDark : Color(hex: 0x1C1C1C) }
        var bottom: Color { self == .team ? Palette.blueDark : Color(hex: 0x121212) }
        /// 上側の光沢の濃さ
        var gloss: Double { self == .team ? 0.12 : 0.06 }
        /// 2 本が接する側の光の線（ふだんは出さない）
        var seamLight: Double { self == .team ? 0 : 0.35 }

        /// 全体の長さ（秒）。黒い幕はゆっくり重く：じわっと動き出して閉じ、しばらく閉じたまま、重く抜ける
        var length: Double { self == .team ? 0.5 : 0.95 }
        /// 画面を替える時刻（帯が画面を覆っている間）
        var swapTime: Double { self == .team ? 0.25 : 0.47 }
        /// 差し込みが終わる時刻と、抜け始める時刻
        var inEnd: Double { self == .team ? 0.22 : 0.38 }
        var outStart: Double { self == .team ? 0.28 : 0.56 }
        /// 下の帯は上の帯より少し遅れる
        var blueDelay: Double { self == .team ? 0.03 : 0.06 }

        /// 差し込み（0〜1 の進み → 0〜1 の位置）。ふだんは勢いよく入って減速、黒い幕は動き出しも遅い
        func easeIn(_ k: Double) -> Double { self == .team ? Ease.outCubic(k) : Ease.inOutCubic(k) }
    }

    /// ふだんの帯の長さと、画面を替える時刻（Curtain.Style.team の値）
    static let length = Style.team.length
    static let swapTime = Style.team.swapTime
}

/// 切り替えの帯。start からの経過時間で描く。帯が出ている間は下の画面を押せないようにする
struct CurtainOverlay: View {
    let start: Date
    var style: Curtain.Style = .team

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
    private func position(_ t: Double) -> Double {
        if t < style.inEnd { return -1 + style.easeIn(Ease.clamp(t / style.inEnd)) }
        if t < style.outStart { return 0 }
        let outLength = style.length - style.outStart - style.blueDelay
        return Ease.inCubic(Ease.clamp((t - style.outStart) / outLength))
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, t: Double) {
        guard t > 0, t < style.length else { return }
        band(in: &context, size: size, top: true, position: position(t), color: style.top)
        band(in: &context, size: size, top: false, position: position(t - style.blueDelay), color: style.bottom)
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
            layer.fill(Path(CGRect(x: 0, y: y1, width: width, height: (y2 - y1) * 0.42)), with: .color(.white.opacity(style.gloss)))
            // 2 本が接する側の細い光の線（黒い幕だけ）
            if style.seamLight > 0 {
                let line = 3 * scale, y = top ? y2 - edge - line : y1 + edge
                layer.fill(Path(CGRect(x: 0, y: y, width: width, height: line)), with: .color(.white.opacity(style.seamLight)))
            }
        }
    }
}
