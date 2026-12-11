import CoreText
import SwiftUI
import UIKit

enum AppFont {
    /// Android 版 assets/fonts/Rakkas-Regular.ttf
    static let rakkas = "Rakkas-Regular"

    /// Teko（Resources/Fonts/Teko-Variable.ttf。Google Fonts・SIL Open Font License）。
    /// 太さを 300〜700 で選べる可変フォント。日本語の文字は iPad の標準フォントで表示される
    static func teko(size: CGFloat, weight: CGFloat = 500) -> UIFont {
        let weightAxis = 0x7767_6874   // 'wght'
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "Teko-Light",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weightAxis: weight],
        ])
        return UIFont(descriptor: descriptor, size: size)
    }
}

/// 英大文字・数字の見た目の上下中央を、枠の中央にそろえた文字。
/// Teko は文字が行の高さの中で上寄りに描かれるので、そのぶん下へずらす
struct CenteredText: View {
    let text: String
    let font: UIFont
    var color: Color = .black

    /// 大文字の高さの中央が、行の高さの中央からどれだけ上にあるか
    private var capCenterOffset: CGFloat {
        let lineHeight = font.ascender - font.descender
        let capCenterFromTop = font.ascender - font.capHeight / 2
        return lineHeight / 2 - capCenterFromTop
    }

    var body: some View {
        Text(text)
            .font(Font(font as CTFont))
            .foregroundStyle(color)
            .offset(y: capCenterOffset)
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
    static let player1Field = Color(hex: 0xFF5722)
    static let player2Field = Color(hex: 0x0025FF)
    static let resumeGreen = Color(hex: 0x4CAF50)
    static let exitRed = Color(hex: 0xF44336)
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
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
