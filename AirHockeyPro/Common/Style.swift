import CoreText
import SwiftUI

enum AppFont {
    /// Android 版 assets/fonts/Rakkas-Regular.ttf
    static let rakkas = "Rakkas-Regular"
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
