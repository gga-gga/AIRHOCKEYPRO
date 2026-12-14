import SwiftUI

/// タイトル画面の詳細・クレジット。左下の VER の札を押すと開く。
///
/// - 暗くなった上に、パネルが少し弾んで開く（見出しの赤と青の帯が左右から差し込み、行が順に出る）
/// - バージョン、効果音のクレジット（OtoLogic・CC BY 4.0、効果音ラボ、ナレーションの ElevenLabs）、
///   イラストのクレジット（チュートリアルの手の Google Gemini）、フォントのライセンス。
///   見出しと CLOSE の間はスクロールできる（クレジットが増えて入りきらなくなったら、上下の端がぼけてスクロールする）
/// - CLOSE かパネルの外を押すと閉じる。OtoLogic と効果音ラボの URL は押すと Safari で開く
struct InfoPanel: View {
    let space: BoardSpace
    let onClose: () -> Void

    @State private var openedAt = Date()
    @State private var closedAt: Date?

    /// アプリのバージョン（Info.plist の CFBundleShortVersionString）とビルド番号
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    /// 閉じる動きの長さ
    private static let closeLength = 0.2

    // 配置（900 x 1300 の座標）
    private static let card = CGRect(x: 100, y: 250, width: 700, height: 770)
    private static let headerHeight: CGFloat = 120
    /// スクロールする欄（見出しの下〜CLOSE の上）
    private static let scrollArea = CGRect(x: 150, y: 385, width: 600, height: 490)
    /// 見出し（VERSION など）の列の幅と、1 行の高さ、段と段の間
    private static let labelWidth: CGFloat = 180
    private static let lineHeight: CGFloat = 40
    private static let rowGap: CGFloat = 60
    private static let closeY: CGFloat = 935

    private struct Row {
        let label: String
        let lines: [Line]
    }

    private struct Line {
        let text: String
        var color: Color = .white
        var link: URL?
    }

    private var rows: [Row] {
        [
            Row(label: "VERSION", lines: [Line(text: "\(Self.version)（ビルド \(Self.build)）")]),
            Row(label: "SOUND", lines: [
                Line(text: "ボタンの音：OtoLogic"),
                Line(text: "https://otologic.jp（CC BY 4.0）", color: Color(hex: 0x6CCFF6),
                     link: URL(string: "https://otologic.jp")),
                Line(text: "試合中の効果音の一部："),
                Line(text: "効果音ラボ"),
                Line(text: "https://soundeffect-lab.info", color: Color(hex: 0x6CCFF6),
                     link: URL(string: "https://soundeffect-lab.info")),
                Line(text: "タイトルのナレーション："),
                Line(text: "ElevenLabs（AI 音声）"),
                Line(text: "そのほかの効果音・BGM："),
                Line(text: "このアプリのために制作"),
            ]),
            Row(label: "ART", lines: [
                Line(text: "チュートリアルの手のイラスト："),
                Line(text: "Google Gemini（AI 画像生成）"),
            ]),
            Row(label: "FONTS", lines: [
                Line(text: "Teko — Indian Type Foundry"),
                Line(text: "Murecho — Neil Summerour"),
                Line(text: "SIL Open Font License 1.1", color: Color(hex: 0x9A9A9A)),
            ]),
        ]
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(openedAt)
            let k = openness(now: timeline.date, t: t)
            ZStack(alignment: .topLeading) {
                // パネルの外：暗くして、押すと閉じる
                Color.black.opacity(0.75 * min(1, k * 1.4))
                    .contentShape(Rectangle())
                    .onTapGesture { close(playSound: true) }
                    .accessibilityHidden(true)

                card(t: t)
                    .opacity(Ease.clamp(k * 2))
                    .scaleEffect(0.86 + 0.14 * Ease.outBack(Ease.clamp(k)), anchor: cardAnchor)
                    .offset(y: space.length(40 * (1 - k)))
            }
            .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
        }
        .onAppear { openedAt = Date() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close(playSound: true) }
    }

    /// 拡大縮小の中心（パネルの中心。画面全体に対する割合）
    private var cardAnchor: UnitPoint {
        let p = space.point(Self.card.midX, Self.card.midY)
        return UnitPoint(x: p.x / max(1, space.container.width), y: p.y / max(1, space.container.height))
    }

    /// 開き具合（0〜1）。開くときは 0.3 秒、閉じるときは 0.2 秒
    private func openness(now: Date, t: Double) -> Double {
        if let closedAt {
            let c = Ease.clamp(now.timeIntervalSince(closedAt) / Self.closeLength)
            return 1 - c * c * c
        }
        return Ease.clamp(t / 0.3)
    }

    private func close(playSound: Bool) {
        guard closedAt == nil else { return }
        if playSound { SoundPlayer.shared.play(.button) }
        closedAt = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeLength) { onClose() }
    }

    // MARK: - パネル

    private func card(t: Double) -> some View {
        let c = Self.card
        return ZStack(alignment: .topLeading) {
            // 台紙（押しても閉じない）
            RoundedRectangle(cornerRadius: space.length(40))
                .fill(Color(hex: 0x0D0D0D))
                .overlay(RoundedRectangle(cornerRadius: space.length(37))
                    .inset(by: space.length(3))
                    .stroke(Color(hex: 0x333333), lineWidth: space.length(3)))
                .shadow(color: .black.opacity(0.6), radius: space.length(15))
                .frame(width: space.length(c.width), height: space.length(c.height))
                .contentShape(Rectangle())
                .onTapGesture {}
                .position(space.point(c.midX, c.midY))

            header(t: t)

            credits(t: t)

            BigCapsuleButton(title: "CLOSE", left: Palette.redDark, right: Palette.blueDark, space: space) {
                close(playSound: false)
            }
            .scaleEffect(0.8)
            .opacity(Ease.clamp((t - 0.4) / 0.2))
            .position(space.point(c.midX, Self.closeY))
        }
        .frame(width: space.container.width, height: space.container.height, alignment: .topLeading)
    }

    /// 見出し：赤と青の帯が左右から差し込み（PRO の札と同じ斜めの塗り分け）、その上に AIR HOCKEY PRO
    private func header(t: Double) -> some View {
        let c = Self.card
        let slide = space.length(700 * (1 - Ease.outCubic(Ease.clamp(t / 0.3))))
        let width = c.width - 20, height = Self.headerHeight - 10
        return ZStack {
            ZStack(alignment: .top) {
                Palette.redDark.offset(x: -slide)
                SlantedHalf().fill(Palette.blueDark).offset(x: slide)
                Rectangle().fill(.white.opacity(0.14))
                    .frame(height: space.length(height * 0.42))
            }
            .clipShape(RoundedRectangle(cornerRadius: space.length(30)))

            CenteredText(text: "AIR HOCKEY PRO", font: AppFont.teko(size: space.length(74), weight: 700), color: .white)
                .fixedSize()
                .shadow(color: .black.opacity(0.5), radius: space.length(3), x: space.length(3), y: space.length(3))
                .opacity(Ease.clamp((t - 0.12) / 0.15))
        }
        .frame(width: space.length(width), height: space.length(height))
        .position(space.point(c.midX, c.minY + 10 + height / 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AIR HOCKEY PRO の詳細")
        .accessibilityAddTraits(.isHeader)
    }

    /// クレジットの段を縦に並べたスクロールする欄。入りきるうちは動かない（bounce もしない）
    private func credits(t: Double) -> some View {
        let area = Self.scrollArea
        let edge = 20 / area.height
        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    if i > 0 {
                        Rectangle().fill(Color(hex: 0x262626))
                            .frame(height: space.length(2))
                            .padding(.vertical, space.length((Self.rowGap - 2) / 2))
                            .opacity(rowAppear(i, t: t))
                    }
                    row(rows[i], index: i, t: t)
                }
            }
            .padding(.vertical, space.length(15))
            .frame(width: space.length(area.width), alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.automatic)
        // 上下の端は少しぼかす（スクロールで隠れていく行が切れて見えないように）
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: edge),
                                     .init(color: .black, location: 1 - edge), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .frame(width: space.length(area.width), height: space.length(area.height))
        .position(space.point(area.midX, area.midY))
    }

    /// 段が出る具合（上の段から順に浮き上がる）
    private func rowAppear(_ index: Int, t: Double) -> Double {
        Ease.clamp((t - 0.18 - Double(index) * 0.07) / 0.2)
    }

    /// 1 段ぶん：左に見出し（VERSION など）、右に中身の行
    private func row(_ row: Row, index: Int, t: Double) -> some View {
        let a = rowAppear(index, t: t)
        let font = Font(AppFont.japanese(size: space.length(25), weight: 600) as CTFont)
        return HStack(alignment: .top, spacing: 0) {
            CenteredText(text: row.label, font: AppFont.teko(size: space.length(36), weight: 600),
                         color: Color(hex: 0x8A8A8A))
                .fixedSize()
                .frame(width: space.length(Self.labelWidth), height: space.length(Self.lineHeight), alignment: .leading)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(row.lines.indices, id: \.self) { j in
                    let line = row.lines[j]
                    Group {
                        if let url = line.link {
                            Link(destination: url) { Text(line.text).underline() }
                                .buttonStyle(PressScaleButtonStyle())   // ほかのボタンと同じ押した反応
                        } else {
                            Text(line.text)
                        }
                    }
                    .font(font)
                    .foregroundStyle(line.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(height: space.length(Self.lineHeight), alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .opacity(a)
        .offset(y: space.length(10 * (1 - Ease.outCubic(a))))
        .accessibilityElement(children: .combine)
    }
}

/// タイトル画面の左下の「VER 1.0 ⓘ」の札。押すと詳細・クレジット（InfoPanel）を開く
struct VersionButton: View {
    let space: BoardSpace
    let action: () -> Void

    static let center = CGPoint(x: 148, y: 1262)
    static let size = CGSize(width: 196, height: 50)

    var body: some View {
        let gray = Color(hex: 0xC8C8C8)
        Button(action: action) {
            HStack(spacing: space.length(12)) {
                CenteredText(text: "VER \(InfoPanel.version)", font: AppFont.teko(size: space.length(30), weight: 500),
                             color: gray)
                    .fixedSize()
                ZStack {
                    Circle().stroke(gray, lineWidth: space.length(2.5))
                    CenteredText(text: "i", font: AppFont.teko(size: space.length(24), weight: 600), color: gray)
                        .fixedSize()
                }
                .frame(width: space.length(26), height: space.length(26))
            }
            .frame(width: space.length(Self.size.width), height: space.length(Self.size.height))
            .background(Capsule().fill(.black.opacity(0.55)))
            .overlay(Capsule().stroke(Color(hex: 0x5A5A5A), lineWidth: space.length(2)))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel("バージョン \(InfoPanel.version)、詳細とクレジット")
    }
}
