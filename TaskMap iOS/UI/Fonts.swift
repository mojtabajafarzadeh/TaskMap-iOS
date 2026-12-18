import CoreGraphics
import CoreText
import SwiftUI
import UIKit

enum FontRegistrar {
    private static var registered = false

    static func register() {
        guard !registered else { return }
        registered = true
        for name in VazirWeight.allFontNames {
            guard let url = fontURL(name) else { continue }
            guard let provider = CGDataProvider(url: url as CFURL),
                  let glyphFont = CGFont(provider) else {
                continue
            }
            _ = CTFontManagerRegisterGraphicsFont(glyphFont, nil)
        }
    }

    private static func fontURL(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "ttf")
            ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Resources/Fonts")
    }
}

enum VazirWeight: String, CaseIterable {
    case regular = "Regular"
    case medium = "Medium"
    case semiBold = "SemiBold"
    case bold = "Bold"

    var postScriptName: String {
        "Vazirmatn-\(rawValue)"
    }

    static var allFontNames: [String] {
        allCases.map(\.postScriptName)
    }
}

extension Font {
    static func vazir(size: CGFloat, weight: VazirWeight = .regular) -> Font {
        .custom(weight.postScriptName, size: size)
    }
}
