import AppKit
import SwiftUI

/// §3 实时预览块（原型 §1，v1.1 S1）：整块铺当前颜色，12pt 圆角 + 发丝边。
/// 左上「实时取色」标签；左下大号 HEX = 点击进「修改色值」输入框（边打边生效，
/// 回车 / 失焦退出，Esc 取消回编辑前色）。
/// RGB / HSL 角标已删（新包 `livePreview.tags`），文字按纯白比色取白 / 深。
struct LivePreviewView: View {
    let color: ColorFormat.RGB
    /// 非 nil 时标签显示「实时取色 · 前景」等后缀（仅前景 / 背景，取色不加）。
    var targetLabel: String?
    /// 写入当前取色（编辑中每个合法输入都提交）。
    var onSetColor: (ColorFormat.RGB) -> Void = { _ in }
    /// 是否在编辑 HEX（挂到 model：翼的 Esc 监听据此让路，不关翼）。
    @Binding var editing: Bool

    @State private var draft = ""
    /// 编辑前颜色（Esc 取消用）。
    @State private var editStart: ColorFormat.RGB?
    @State private var escMonitor: Any?
    @State private var hovering = false
    @FocusState private var focused: Bool
    @FocusState private var fieldFocused: Bool

    private var hex: String { ColorFormat.hexString(color) }

    var body: some View {
        VStack(spacing: 0) {
            Text(label)
                .font(PanelToken.Typography.liveLabel)
                .kerning(PanelToken.Kern.liveLabel)
                .foregroundStyle(ink.opacity(PanelToken.Component.mainPanel.livePreview.labelOpacity))
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 20)

            Spacer(minLength: 0)

            hexArea
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PanelToken.Space.previewPadX)
        .padding(.vertical, PanelToken.Space.previewPadY)
        .frame(width: PanelToken.Size.content, height: PanelToken.Size.previewHeight)
        .background(Color(color), in: RoundedRectangle(cornerRadius: PanelToken.Radius.preview))
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Radius.preview)
                .strokeBorder(PanelToken.swatchHairline, lineWidth: 1)
        )
        // 原型：transition background .08s linear。
        .animation(.linear(duration: 0.08), value: color)
        // 点到别的窗口 / 其他 App：也算确认（退出编辑，保留已生效颜色）。
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if editing { endEditing() }
        }
        .onDisappear {
            endEditing()
        }
    }

    @ViewBuilder
    private var hexArea: some View {
        if editing {
            hexField
        } else {
            hexButton
        }
    }

    /// 大号 HEX = 可点击进入「修改色值」（DESIGN-SPEC S1 / `hexCopy` 位）：无底色；
    /// 悬停或键盘聚焦显 tooltip；聚焦画 2px 强调色焦点环外偏 2px；
    /// tooltip 左缘对齐 HEX 左缘、不超色卡。
    private var hexButton: some View {
        Button(action: beginEditing) {
            Text(hex)
                .font(PanelToken.Typography.liveHex)
                .kerning(PanelToken.Kern.liveHex)
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelButtonStyle(cornerRadius: PanelToken.Component.mainPanel.livePreview.HexCopy.radius))
        .onHover { hovering = $0 }
        .focusable()
        .focused($focused)
        .focusEffectDisabled(true)
        .onAppear {
            // macOS 会把初始焦点给第一个 focusable 视图：启动后清一次，
            // 避免 HEX 的聚焦态（2px 焦点环 + tooltip）在无交互时就显示。
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                if !hovering { focused = false }
            }
        }
        .overlay {
            if focused {
                // 2px 强调色描边、外偏 2px（token: hexCopy.focusRing）。
                RoundedRectangle(cornerRadius: PanelToken.Component.mainPanel.livePreview.HexCopy.radius)
                    .strokeBorder(
                        PanelToken.Component.mainPanel.livePreview.HexCopy.focusRingColor,
                        lineWidth: 2
                    )
                    .padding(-PanelToken.Component.mainPanel.livePreview.HexCopy.focusRingOutset)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topLeading) {
            TipBubble(text: L10n.tr("修改色值"), visible: hovering || focused)
        }
        .accessibilityLabel(L10n.trf("修改色值 %@", hex))
    }

    /// 原地输入框：合法即写回（边打边提交），非法画红边不提交。
    private var hexField: some View {
        let bad = ColorFormat.parseHex(draft) == nil
        return TextField("", text: $draft)
            .textFieldStyle(.plain)
            .font(PanelToken.Typography.liveHex)
            .kerning(PanelToken.Kern.liveHex)
            .foregroundStyle(ink)
            .focused($fieldFocused)
            .onSubmit { endEditing() }
            .onChange(of: draft) { _, new in
                if let rgb = ColorFormat.parseHex(new) { onSetColor(rgb) }
            }
            .onChange(of: fieldFocused) { _, isFocused in
                if !isFocused { endEditing() }
            }
            .padding(.horizontal, PanelToken.Space.scale4)
            .overlay(
                RoundedRectangle(cornerRadius: PanelToken.Component.mainPanel.livePreview.HexCopy.radius)
                    .strokeBorder(
                        bad ? PanelToken.invalidBorder
                            : PanelToken.Component.mainPanel.livePreview.HexCopy.focusRingColor,
                        lineWidth: PanelToken.Component.mainPanel.livePreview.HexCopy.editBorderWidth
                    )
            )
            .accessibilityLabel(L10n.tr("修改色值"))
    }

    // MARK: - 编辑生命周期

    private func beginEditing() {
        guard !editing else { return }
        editStart = color
        draft = hex
        editing = true
        DispatchQueue.main.async { fieldFocused = true }
        // Esc = 取消；鼠标点到输入框外 = 确认退出（回车之外的确认动作）。
        escMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            if event.type == .leftMouseDown {
                if !isClickInsideField(event) { endEditing() }
                return event
            }
            guard event.keyCode == 53 else { return event }
            cancelEditing()
            return nil
        }
    }

    /// 鼠标是否点在本输入框（field editor 及其祖先链）上：是则保持编辑（可调光标）。
    private func isClickInsideField(_ event: NSEvent) -> Bool {
        var view = event.window?.contentView?.hitTest(event.locationInWindow)
        while let current = view {
            if current is NSTextView || current is NSTextField { return true }
            view = current.superview
        }
        return false
    }

    /// Esc：退出编辑并回到编辑前颜色。
    private func cancelEditing() {
        if let start = editStart { onSetColor(start) }
        endEditing()
    }

    /// 回车 / 失焦：退出编辑，非法草稿丢弃、显示回当前色。
    private func endEditing() {
        guard editing else { return }
        editing = false
        editStart = nil
        fieldFocused = false
        if let monitor = escMonitor {
            escMonitor = nil
            // 不在 monitor 自己的回调里同步摘除（AppKit 历史崩溃模式）。
            DispatchQueue.main.async { NSEvent.removeMonitor(monitor) }
        }
    }

    private var label: String {
        L10n.tr("实时取色") + (targetLabel.map { " · \($0)" } ?? "")
    }

    // MARK: - 自适应文字色

    private var inkIsWhite: Bool { PanelToken.liveInkIsWhite(color) }

    private var ink: Color {
        inkIsWhite ? PanelToken.liveInkLight : PanelToken.liveInkDark
    }
}
