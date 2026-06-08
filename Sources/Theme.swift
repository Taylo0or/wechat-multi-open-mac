import SwiftUI
import AppKit

extension Color {
    /// 跟随明暗外观自动切换的动态颜色
    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil, dynamicProvider: { ap in
            ap.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }))
    }
}

/// 视觉主题：微信绿强调色 + 浅/深双色板，毛玻璃质感
enum Theme {
    // 品牌强调色（明暗一致）
    static let accent = Color(red: 0.027, green: 0.757, blue: 0.376)   // #07C160 微信绿
    static let accentDim = Color(red: 0.02, green: 0.6, blue: 0.30)
    static let danger = Color(red: 0.93, green: 0.33, blue: 0.33)

    // 背景渐变
    static let bgTop = Color.adaptive(
        light: NSColor(srgbRed: 0.96, green: 0.97, blue: 0.98, alpha: 1),
        dark:  NSColor(srgbRed: 0.09, green: 0.10, blue: 0.12, alpha: 1))
    static let bgBottom = Color.adaptive(
        light: NSColor(srgbRed: 0.90, green: 0.92, blue: 0.95, alpha: 1),
        dark:  NSColor(srgbRed: 0.04, green: 0.05, blue: 0.06, alpha: 1))

    // 卡片 / 控件填充与描边
    static let card = Color.adaptive(
        light: NSColor(white: 1.0, alpha: 0.55),
        dark:  NSColor(white: 1.0, alpha: 0.045))
    static let cardStroke = Color.adaptive(
        light: NSColor(white: 0.0, alpha: 0.08),
        dark:  NSColor(white: 1.0, alpha: 0.08))
    static let fill = Color.adaptive(
        light: NSColor(white: 0.0, alpha: 0.05),
        dark:  NSColor(white: 1.0, alpha: 0.07))
    static let fillStrong = Color.adaptive(
        light: NSColor(white: 0.0, alpha: 0.10),
        dark:  NSColor(white: 1.0, alpha: 0.14))
    static let footerBar = Color.adaptive(
        light: NSColor(white: 0.0, alpha: 0.04),
        dark:  NSColor(white: 0.0, alpha: 0.25))

    // 文本
    static let textPrimary = Color.adaptive(
        light: NSColor(white: 0.0, alpha: 0.88),
        dark:  NSColor(white: 1.0, alpha: 0.95))
    static let textSecondary = Color.adaptive(
        light: NSColor(white: 0.0, alpha: 0.5),
        dark:  NSColor(white: 1.0, alpha: 0.55))

    static var backgroundGradient: LinearGradient {
        LinearGradient(colors: [bgTop, bgBottom],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accentDim],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// 主行动按钮样式（绿色渐变胶囊）
struct PrimaryButtonStyle: ButtonStyle {
    var disabled = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(disabled ? AnyShapeStyle(Theme.fillStrong)
                                   : AnyShapeStyle(Theme.accentGradient))
            )
            .shadow(color: disabled ? .clear : Theme.accent.opacity(0.35),
                    radius: configuration.isPressed ? 4 : 12, y: 4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 次级按钮样式（描边胶囊）
struct GhostButtonStyle: ButtonStyle {
    var tint: Color = Theme.textPrimary
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(configuration.isPressed ? Theme.fillStrong : Theme.fill)
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Theme.cardStroke, lineWidth: 1))
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - 主题模式

enum ThemeMode: Int, CaseIterable {
    case system = 0, light = 1, dark = 2
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light:  return "sun.max.fill"
        case .dark:   return "moon.fill"
        }
    }
    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light:  return "浅色"
        case .dark:   return "深色"
        }
    }
    /// 应用到 AppKit 层（窗口、标题栏、弹窗、原生控件）
    func applyToApp() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light:  NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:   NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
