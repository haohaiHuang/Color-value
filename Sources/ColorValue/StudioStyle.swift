import SwiftUI

/// Workspace chrome stays neutral so that a palette never tints its own surroundings.
enum StudioStyle {
    static let heading = Font.system(size: 16, weight: .semibold)
    static let body = Font.system(size: 14)
    static let label = Font.system(size: 13, weight: .medium)
    static let note = Font.system(size: 12)
    static let number = Font.system(size: 13, design: .monospaced)
    static let ink = PanelToken.textPrimary
    static let muted = PanelToken.textSecondary
    static let line = Color.primary.opacity(0.10)
    static let raised = Color.primary.opacity(0.055)
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let canvas = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 0.105, alpha: 1)
            : NSColor(srgbRed: 0.962, green: 0.960, blue: 0.950, alpha: 1)
    })
    static let radius: CGFloat = 8
    static let control: CGFloat = 30
    static let gap: CGFloat = 12
    static let inset: CGFloat = 20
}

struct StudioButtonStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let foreground = !isEnabled ? PanelToken.textTertiary
            : primary ? (scheme == .dark ? Color.black : .white) : StudioStyle.ink
        return configuration.label.font(StudioStyle.label)
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .frame(minHeight: StudioStyle.control)
            .background(primary && isEnabled ? StudioStyle.ink : StudioStyle.raised,
                        in: RoundedRectangle(cornerRadius: StudioStyle.radius, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(Rectangle())
    }
}

extension View {
    func studioIcon(_ label: String) -> some View {
        font(.system(size: 14, weight: .medium))
            .frame(width: StudioStyle.control, height: StudioStyle.control)
            .contentShape(Rectangle()).accessibilityLabel(label).help(label)
    }
}
