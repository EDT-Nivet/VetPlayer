//
//  ThemeManager.swift
//  VetPlayer
//
//  Created by Tevin Jones on 12/11/26.
//

import SwiftUI
import Combine

enum AppTheme: String, CaseIterable, Identifiable {
    case classic = "Classic"
    case modern = "Modern"
    case futuristic = "Futuristic"
    case custom = "Custom"
    
    var id: String { rawValue }
}

@MainActor
class ThemeManager: ObservableObject {
    static let shared = ThemeManager()
    
    @AppStorage("selectedTheme") var selectedTheme: AppTheme = .modern
    @AppStorage("customAccentHex") var customAccentHex: String = "#007AFF"
    @AppStorage("uiScale") var uiScale: Double = 1.0
    @AppStorage("showTooltips") var showTooltips: Bool = true
    
    var accentColor: Color {
        switch selectedTheme {
        case .classic: return .blue
        case .modern: return .indigo
        case .futuristic: return .cyan
        case .custom: return Color(hex: customAccentHex) ?? .blue
        }
    }
    
    var cornerRadius: CGFloat {
        switch selectedTheme {
        case .classic: return 4
        case .modern: return 10
        case .futuristic: return 16
        case .custom: return 10
        }
    }
    
    var fontDesign: Font.Design {
        switch selectedTheme {
        case .classic: return .default
        case .modern: return .rounded
        case .futuristic: return .monospaced
        case .custom: return .default
        }
    }
    
    func zoomIn() {
        uiScale = min(1.5, uiScale + 0.1)
    }
    
    func zoomOut() {
        uiScale = max(0.75, uiScale - 0.1)
    }
    
    func resetZoom() {
        uiScale = 1.0
    }
}

// MARK: - Conditional Tooltip Modifier
struct ConditionalTooltip: ViewModifier {
    let text: String
    @ObservedObject var theme = ThemeManager.shared
    
    func body(content: Content) -> some View {
        if theme.showTooltips {
            content.help(text)
        } else {
            content
        }
    }
}

extension View {
    func appTooltip(_ text: String) -> some View {
        modifier(ConditionalTooltip(text: text))
    }
}

// MARK: - Hex Color Helpers
extension Color {
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        guard Scanner(string: hex).scanHexInt64(&int) else { return nil }
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
    
    func toHex() -> String {
        #if os(macOS)
        guard let nsColor = NSColor(self).usingColorSpace(.sRGB) else { return "#007AFF" }
        let r = Int(nsColor.redComponent * 255)
        let g = Int(nsColor.greenComponent * 255)
        let b = Int(nsColor.blueComponent * 255)
        #else
        var rF: CGFloat = 0, gF: CGFloat = 0, bF: CGFloat = 0, aF: CGFloat = 0
        UIColor(self).getRed(&rF, green: &gF, blue: &bF, alpha: &aF)
        let r = Int(rF * 255), g = Int(gF * 255), b = Int(bF * 255)
        #endif
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
