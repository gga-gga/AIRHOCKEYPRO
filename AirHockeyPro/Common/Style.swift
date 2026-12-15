import CoreText
import SwiftUI
import UIKit

enum AppFont {
    /// 可変フォントの太さの軸 'wght'
    private static let weightAxis = 0x7767_6874

    /// Teko（Resources/Fonts/Teko-Variable.ttf。Google Fonts・SIL Open Font License）。
    /// 太さを 300〜700 で選べる可変フォント。Teko にない日本語の文字は Murecho で表示する
    /// （CenteredText では大きさもそろえる。MixedText を参照）
    static func teko(size: CGFloat, weight: CGFloat = 500) -> UIFont {
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "Teko-Light",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weightAxis: weight],
            .cascadeList: [murechoDescriptor(weight: japaneseWeight(forTeko: weight))],
        ])
        return UIFont(descriptor: descriptor, size: size)
    }

    /// Teko の文字に混ざる日本語（Murecho）の大きさ（Teko の文字の大きさに対する比）。
    /// 同じ大きさのままだと、Teko の大文字（1 em の 0.63）がかな（0.87）より 3 割ほど小さく見えるので、
    /// 日本語を小さくして、かなが Teko の大文字より 1 割ほど高いくらいにそろえる
    static let japaneseScale: CGFloat = 0.83

    /// Teko の文字に混ざる日本語を持ち上げる量（日本語の文字の大きさに対する比）。
    /// 同じベースラインのままだと、かなが Teko より下に出て日本語が下がって見えるので、上下の端がそろうくらい上げる
    static let japaneseRise: CGFloat = 0.07

    /// Murecho のかな・漢字が描かれる上端・下端（ベースラインからの高さ。1 em に対する比。上下中央をそろえるのに使う）
    static let japaneseInkTop: CGFloat = 0.83
    static let japaneseInkBottom: CGFloat = -0.07

    /// Teko の太さに合う Murecho の太さ（かなは線が細く見えるので少し太くする）
    static func japaneseWeight(forTeko weight: CGFloat) -> CGFloat {
        min(900, weight + 100)
    }

    /// Teko のフォントの太さ（可変フォントの値。読めなければ 500）
    static func tekoWeight(of font: UIFont) -> CGFloat {
        let key = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
        let variations = font.fontDescriptor.fontAttributes[key] as? NSDictionary
        let value = variations?[NSNumber(value: weightAxis)] as? NSNumber
        return value.map { CGFloat(truncating: $0) } ?? 500
    }

    /// 文字が Teko にあるか（なければ日本語として Murecho で出す）
    static func tekoHasGlyph(_ character: Character) -> Bool {
        let utf16 = Array(String(character).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
        return CTFontGetGlyphsForCharacters(tekoCoverageFont, utf16, &glyphs, utf16.count)
    }

    private static let tekoCoverageFont = CTFontCreateWithName("Teko-Light" as CFString, 20, nil)

    /// 日本語の文字用の Murecho（Resources/Fonts/Murecho-Variable.ttf。Google Fonts・SIL Open Font License）。
    /// 太さを 100〜900 で選べる可変フォント
    static func japanese(size: CGFloat, weight: CGFloat = 700) -> UIFont {
        UIFont(descriptor: murechoDescriptor(weight: weight), size: size)
    }

    private static func murechoDescriptor(weight: CGFloat) -> UIFontDescriptor {
        UIFontDescriptor(fontAttributes: [
            .name: "Murecho-Thin",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weightAxis: weight],
        ])
    }
}

/// 英大文字・数字の見た目の上下中央を、枠の中央にそろえた文字。
/// Teko は文字が行の高さの中で上寄りに描かれるので、そのぶん下へずらす
struct CenteredText: View {
    let text: String
    let font: UIFont
    var color: Color = .black

    /// 大文字の高さの中央が、行の高さの中央からどれだけ上にあるか（入力欄でも使う）
    static func capCenterOffset(_ font: UIFont) -> CGFloat {
        let lineHeight = font.ascender - font.descender
        let capCenterFromTop = font.ascender - font.capHeight / 2
        return lineHeight / 2 - capCenterFromTop
    }

    var body: some View {
        if let mixed = MixedText(text: text, font: font) {
            Text(mixed.attributed)
                .foregroundStyle(color)
                .offset(y: mixed.centerOffset)
        } else {
            Text(text)
                .font(Font(font as CTFont))
                .foregroundStyle(color)
                .offset(y: Self.capCenterOffset(font))
        }
    }
}

/// 英数字（Teko）と日本語（Murecho）が混ざった文字列。日本語を AppFont.japaneseScale の大きさにし、
/// AppFont.japaneseRise だけ持ち上げて、英数字と日本語の大きさと高さをそろえる。日本語を含まなければ nil
struct MixedText {
    let attributed: AttributedString
    /// 持ち上げた日本語も含めた文字全体の見た目の上下中央を、行の中央にそろえるずれ
    let centerOffset: CGFloat

    init?(text: String, font: UIFont) {
        guard text.contains(where: { !AppFont.tekoHasGlyph($0) }) else { return nil }
        let japanese = AppFont.japanese(size: font.pointSize * AppFont.japaneseScale,
                                        weight: AppFont.japaneseWeight(forTeko: AppFont.tekoWeight(of: font)))
        let rise = japanese.pointSize * AppFont.japaneseRise

        // Teko にある文字とない文字で区切り、それぞれのフォントを付ける（空白は前の文字に続ける）
        var result = AttributedString()
        var run = ""
        var runIsTeko: Bool?
        var hasTeko = false, hasJapanese = false
        /// Teko のフォントを付けた区切りがあるか（空白だけの区切りも含む。行の高さに Teko の上下の幅が入るか）
        var usesTekoFont = false
        func flush() {
            guard !run.isEmpty, let isTeko = runIsTeko else { return }
            if isTeko { usesTekoFont = true }
            var part = AttributedString(run)
            part.swiftUI.font = Font((isTeko ? font : japanese) as CTFont)
            if !isTeko { part.swiftUI.baselineOffset = rise }
            result += part
            run = ""
        }
        for character in text {
            let isTeko = character == " " ? (runIsTeko ?? true) : AppFont.tekoHasGlyph(character)
            if character != " " {
                if isTeko { hasTeko = true } else { hasJapanese = true }
            }
            if isTeko != runIsTeko {
                flush()
                runIsTeko = isTeko
            }
            run.append(character)
        }
        flush()
        attributed = result

        // 行の上下の幅は、実際に使っているフォントだけで決まる。日本語だけの名前には Teko の文字がないので、
        // Teko の深い下側（descender）を入れて計算すると行を実際より高く見積もり、文字が下にずれる
        let ascent = usesTekoFont ? max(font.ascender, japanese.ascender + rise) : japanese.ascender + rise
        let descent = usesTekoFont ? min(font.descender, japanese.descender + rise) : japanese.descender + rise
        // 文字が描かれる上端・下端（ベースラインから上を正）。英数字は Teko の大文字、日本語は持ち上げたかな・漢字
        var inkTop = -CGFloat.infinity, inkBottom = CGFloat.infinity
        if hasTeko {
            inkTop = font.capHeight
            inkBottom = 0
        }
        if hasJapanese {
            inkTop = max(inkTop, japanese.pointSize * AppFont.japaneseInkTop + rise)
            inkBottom = min(inkBottom, japanese.pointSize * AppFont.japaneseInkBottom + rise)
        }
        let inkCenter = (inkTop + inkBottom) / 2
        centerOffset = (ascent - descent) / 2 - (ascent - inkCenter)
    }

    /// 日本語を含めば大きさをそろえた文字、含まなければそのフォントの文字
    static func text(_ string: String, font: UIFont) -> Text {
        if let mixed = MixedText(text: string, font: font) {
            return Text(mixed.attributed)
        }
        return Text(string).font(Font(font as CTFont))
    }
}

enum FontRegistry {
    /// バンドルに含まれる .ttf を登録する（Info.plist の UIAppFonts の代わり）
    static func registerBundledFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    static let buttonBlack = Color(hex: 0x050505)
}

/// 黒地に白文字の角丸ボタン
struct BlackButtonStyle: ButtonStyle {
    var fontSize: CGFloat
    var cornerRadius: CGFloat
    var fill: Color = .buttonBlack

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .black))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: cornerRadius).fill(fill))
            .shadow(color: .black.opacity(0.35), radius: 3, x: 2, y: 2)
            // 横長のボタンなので縮みは控えめに
            .modifier(PressFeedback(isPressed: configuration.isPressed, pressedScale: 0.96))
    }
}

extension View {
    /// ボタンが押し込まれた瞬間にボタン音を鳴らす。ButtonStyle の中で isPressed を渡して使う
    func pressSound(_ isPressed: Bool) -> some View {
        onChange(of: isPressed) { _, pressed in
            if pressed { SoundPlayer.shared.play(.button) }
        }
    }
}
