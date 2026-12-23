import AppKit
import SwiftUI

struct StudioCardComparison: Equatable {
    enum Placement: Equatable {
        case nearby, overlapping
    }

    enum Grade: Equatable {
        case aaa, aa, largeAA, fail

        func title(language: String) -> String {
            switch self {
            case .aaa: "AAA"
            case .aa: "AA"
            case .largeAA: language == "en" ? "Large AA" : "大字 AA"
            case .fail: language == "en" ? "Fail" : "未通过"
            }
        }
    }

    static let maximumGap: CGFloat = 24

    let foreground: ColorFormat.RGB
    let background: ColorFormat.RGB
    let placement: Placement
    let result: Contrast.Result

    var grade: Grade {
        if result.normalAAA { return .aaa }
        if result.normalAA { return .aa }
        if result.largeAA { return .largeAA }
        return .fail
    }

    static func closest(
        to index: Int,
        among cards: [(color: ColorFormat.RGB, frame: CGRect)]
    ) -> Self? {
        let card = cards[index]
        var closest: (index: Int, rank: (Int, CGFloat, CGFloat))?
        for (otherIndex, other) in cards.enumerated() where otherIndex != index {
            let gapX = max(0, card.frame.minX - other.frame.maxX, other.frame.minX - card.frame.maxX)
            let gapY = max(0, card.frame.minY - other.frame.maxY, other.frame.minY - card.frame.maxY)
            let gap = hypot(gapX, gapY)
            guard gap <= maximumGap else { continue }

            let overlap = !card.frame.intersection(other.frame).isEmpty
            let centerDistance = hypot(card.frame.midX - other.frame.midX, card.frame.midY - other.frame.midY)
            let rank = (overlap ? 0 : 1, gap, centerDistance)
            if let closest, closest.rank <= rank { continue }
            closest = (otherIndex, rank)
        }

        guard let closest else { return nil }
        let foreground = cards[closest.index].color
        return Self(
            foreground: foreground,
            background: card.color,
            placement: closest.rank.0 == 0 ? .overlapping : .nearby,
            result: Contrast.evaluate(fg: foreground, bg: card.color)
        )
    }
}

@MainActor
final class StudioCards: NSObject, ObservableObject, NSWindowDelegate {
    @Published private(set) var count = 0
    var onEdit: ((ColorFormat.RGB) -> Void)?
    var onCompare: ((ColorFormat.RGB, ColorFormat.RGB) -> Void)?

    private var panels: [StudioCardPanel] = []
    private weak var editing: StudioCardPanel?
    @Published private(set) var editingColor: ColorFormat.RGB?

    func finishEdit(_ replacement: ColorFormat.RGB?) {
        defer {
            editing = nil
            editingColor = nil
        }
        guard let panel = editing, let replacement else { return }
        panel.color = replacement
        panel.title = ColorFormat.hexString(replacement)
        panel.state.isHovered = false
        installContent(in: panel)
        panel.orderFrontRegardless()
        updateComparisons()
    }

    isolated deinit {
        for panel in panels {
            panel.delegate = nil
            panel.close()
        }
    }

    func pin(_ color: ColorFormat.RGB) {
        let panel = StudioCardPanel(color: color, origin: nextOrigin())
        installContent(in: panel)
        panel.delegate = self
        panels.append(panel)
        panel.orderFrontRegardless()
        updateComparisons()
        count = panels.count
    }

    private func installContent(in panel: StudioCardPanel) {
        let view = StudioCardView(
            color: panel.color,
            state: panel.state,
            edit: { [weak self, weak panel] in
                guard let self, let panel else { return }
                editing = panel
                editingColor = panel.color
                onEdit?(panel.color)
            },
            compare: { [weak self] pair in self?.onCompare?(pair.foreground, pair.background) },
            close: { [weak panel] in panel?.close() }
        )
        panel.contentView = StudioCardHostingView(rootView: view, state: panel.state)
    }

    var paletteSeed: StudioSeed? {
        // Read cards in desktop order. The leftmost one provides the background.
        let ordered = panels.sorted {
            if $0.frame.minX == $1.frame.minX { return $0.frame.maxY > $1.frame.maxY }
            return $0.frame.minX < $1.frame.minX
        }
        return StudioSeed(ordered.map(\.color))
    }

    func revealAll() {
        for panel in panels {
            panel.orderFrontRegardless()
        }
        updateComparisons()
    }

    func closeAll() {
        guard !panels.isEmpty else { return }
        finishEdit(nil)
        let closing = panels
        panels.removeAll()
        for panel in closing {
            panel.delegate = nil
            panel.close()
        }
        count = 0
    }

    func windowDidMove(_ notification: Notification) {
        updateComparisons()
    }

    func windowWillClose(_ notification: Notification) {
        guard let panel = notification.object as? StudioCardPanel,
              let index = panels.firstIndex(where: { $0 === panel }) else { return }
        panel.delegate = nil
        if editing === panel { finishEdit(nil) }
        panels.remove(at: index)
        updateComparisons()
        count = panels.count
    }

    private func updateComparisons() {
        let frames = panels.map { (color: $0.color, frame: $0.frame) }
        for (index, panel) in panels.enumerated() {
            let comparison = StudioCardComparison.closest(to: index, among: frames)
            if panel.state.comparison != comparison {
                panel.state.comparison = comparison
            }
        }
    }

    private func nextOrigin() -> NSPoint {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else {
            return .zero
        }
        let visible = screen.visibleFrame
        let size = StudioCardPanel.size
        let margin = PanelToken.Space.scale16
        let gap = StudioCardComparison.maximumGap + PanelToken.Space.scale8
        let columns = max(1, Int((visible.width - 2 * margin + gap) / (size.width + gap)))
        let rows = max(1, Int((visible.height - 2 * margin + gap) / (size.height + gap)))
        let right = max(visible.minX, visible.maxX - margin - size.width)
        let top = max(visible.minY, visible.maxY - margin - size.height)
        let occupied = panels.map { $0.frame.insetBy(dx: -gap, dy: -gap) }

        for row in 0..<rows {
            for column in 0..<columns {
                let origin = NSPoint(
                    x: right - CGFloat(column) * (size.width + gap),
                    y: top - CGFloat(row) * (size.height + gap)
                )
                let frame = NSRect(origin: origin, size: size)
                if !occupied.contains(where: { $0.intersects(frame) }) {
                    return origin
                }
            }
        }

        let offset = CGFloat(panels.count % 8) * margin
        return NSPoint(x: max(visible.minX, right - offset), y: max(visible.minY, top - offset))
    }
}

@MainActor
private final class StudioCardState: ObservableObject {
    @Published var comparison: StudioCardComparison?
    @Published var isHovered = false
}

@MainActor
private final class StudioCardPanel: NSPanel {
    static let size = NSSize(width: 204, height: 128)

    var color: ColorFormat.RGB
    let state = StudioCardState()

    init(color: ColorFormat.RGB, origin: NSPoint) {
        self.color = color
        super.init(
            contentRect: NSRect(origin: origin, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        title = ColorFormat.hexString(color)
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isExcludedFromWindowsMenu = true
        isReleasedWhenClosed = false
        allowsToolTipsWhenApplicationIsInactive = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
    }
}

/// 在其他应用处于前台时也显示桌面色卡操作。
@MainActor
private final class StudioCardHostingView: NSHostingView<StudioCardView> {
    private let state: StudioCardState

    init(rootView: StudioCardView, state: StudioCardState) {
        self.state = state
        super.init(rootView: rootView)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        ))
    }

    @available(*, unavailable)
    required init(rootView: StudioCardView) { fatalError("Use init(rootView:state:)") }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Programmatic view only") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) {
        state.isHovered = true
        super.mouseEntered(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        state.isHovered = false
        super.mouseExited(with: event)
    }
}

private struct StudioCardView: View {
    let color: ColorFormat.RGB
    @ObservedObject var state: StudioCardState
    let edit: () -> Void
    let compare: (StudioCardComparison) -> Void
    let close: () -> Void

    @State private var language = L10n.lang
    @State private var copied = false

    private var hex: String { ColorFormat.hexString(color) }
    private var ink: Color { inkIsWhite ? PanelToken.liveInkLight : PanelToken.liveInkDark }
    private var inkIsWhite: Bool { PanelToken.liveInkIsWhite(color) }

    var body: some View {
        ZStack {
            Color(color)
                .gesture(WindowDragGesture())

            if let pair = state.comparison, pair.placement == .overlapping {
                VStack(alignment: .leading, spacing: PanelToken.Space.scale2) {
                    Text(localized("大字样张", "Large text"))
                        .font(PanelToken.Typography.sampleLargeRegular)
                    Text(localized("正文样张", "Body text"))
                        .font(PanelToken.Typography.sampleBodyRegular)
                }
                .foregroundStyle(Color(pair.foreground))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, PanelToken.Space.scale12)
                .allowsHitTesting(false)
            }

            VStack {
                if state.isHovered {
                    tools
                }
                Spacer()
                    .allowsHitTesting(false)
                footer
            }
            .padding(PanelToken.Space.scale8)
        }
        .frame(width: StudioCardPanel.size.width, height: StudioCardPanel.size.height)
        .clipShape(.rect(cornerRadius: PanelToken.Radius.swatch))
        .overlay {
            RoundedRectangle(cornerRadius: PanelToken.Radius.swatch)
                .strokeBorder(ink.opacity(0.22))
                .allowsHitTesting(false)
        }
        .foregroundStyle(ink)
        .onReceive(NotificationCenter.default.publisher(for: MenuController.languageDidChange)) { _ in
            language = L10n.lang
        }
    }

    private var tools: some View {
        HStack(spacing: PanelToken.Space.scale2) {
            Spacer()
                .allowsHitTesting(false)
            let carry = localized("拖出颜色", "Drag color")
            StudioColorDragView(color: color, hint: carry, whiteInk: inkIsWhite)
                .frame(width: 26, height: 22)
                .swatchReadout(color, minimum: Contrast.normalAA)
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(ink.opacity(0.3)) }
            tool("pencil", localized("在工作台中编辑", "Edit in Studio"), action: edit)
            tool("xmark", localized("关闭色卡", "Close card"), action: close)
        }
    }

    private var footer: some View {
        HStack(spacing: PanelToken.Space.scale4) {
            if state.isHovered {
                Button(action: copyHex) {
                    Text(copied ? localized("已复制", "Copied") : hex)
                        .font(PanelToken.Typography.chipHex)
                        .swatchReadout(color)
                        .padding(.horizontal, PanelToken.Space.scale4)
                        .padding(.vertical, PanelToken.Space.scale4)
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(ink.opacity(0.3)) }
                }
                .buttonStyle(.plain)
                .help(localized("复制 HEX", "Copy HEX"))
                .accessibilityLabel(localized("复制 HEX", "Copy HEX"))
                .accessibilityValue(hex)
            } else {
                Text(hex)
                    .font(PanelToken.Typography.chipHex)
                    .swatchReadout(color)
                    .padding(.horizontal, PanelToken.Space.scale4)
                    .padding(.vertical, PanelToken.Space.scale4)
                    .allowsHitTesting(false)
            }

            Spacer(minLength: 0)
                .allowsHitTesting(false)

            if let pair = state.comparison {
                Button {
                    compare(pair)
                } label: {
                    HStack(spacing: PanelToken.Space.scale4) {
                        Text(Contrast.ratioText(pair.result))
                            .font(PanelToken.Typography.chipHex)
                        Text(pair.grade.title(language: language))
                            .font(PanelToken.Typography.gradeMark)
                        Image(systemName: "arrow.up.right")
                            .font(PanelToken.Typography.iconMark)
                    }
                    .lineLimit(1)
                    .fixedSize()
                    .swatchReadout(color)
                    .padding(.horizontal, PanelToken.Space.scale6)
                    .padding(.vertical, PanelToken.Space.scale4)
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(ink.opacity(0.3)) }
                }
                .buttonStyle(.plain)
                .help(localized("在工作台中比较", "Compare in Studio"))
                .accessibilityHint(localized("在工作台中比较", "Compare in Studio"))
            }
        }
        .onChange(of: state.isHovered) {
            if !state.isHovered { copied = false }
        }
    }

    private func tool(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(PanelToken.Typography.iconMark)
                .frame(width: 26, height: 22)
                .swatchReadout(color, minimum: Contrast.normalAA)
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(ink.opacity(0.3)) }
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func copyHex() {
        NSPasteboard.general.clearContents()
        copied = NSPasteboard.general.setString(hex, forType: .string)
    }

    private func localized(_ zh: String, _ en: String) -> String {
        language == "en" ? en : zh
    }
}

private struct StudioColorDragView: NSViewRepresentable {
    let color: ColorFormat.RGB
    let hint: String
    let whiteInk: Bool

    func makeNSView(context: Context) -> DragImage {
        let image = DragImage()
        image.imageScaling = .scaleNone
        return image
    }

    func updateNSView(_ view: DragImage, context: Context) {
        view.color = NSColor(
            srgbRed: CGFloat(color.r) / 255,
            green: CGFloat(color.g) / 255,
            blue: CGFloat(color.b) / 255,
            alpha: 1
        )
        view.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: hint)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        view.contentTintColor = whiteInk ? .white : .black
        view.toolTip = hint
        view.setAccessibilityLabel(hint)
    }

    final class DragImage: NSImageView {
        var color = NSColor.clear

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        // 原生色值拖放向支持 AppKit 色值的接收端传递 NSColor。
        override func mouseDown(with event: NSEvent) {}

        override func mouseDragged(with event: NSEvent) {
            NSColorPanel.dragColor(color, with: event, from: self)
        }
    }
}
