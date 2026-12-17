import AppKit
import SwiftUI

// MARK: - 按钮样式

/// 全局面板按钮：按下缩放 0.95、加深底色（原型 .ct-btn:active）。
struct PanelButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = PanelToken.Radius.button

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .background(
                configuration.isPressed ? PanelToken.buttonPressed : Color.clear,
                in: RoundedRectangle(cornerRadius: cornerRadius)
            )
            .contentShape(Rectangle())
    }
}

// MARK: - 气泡提示

/// 按钮上方的深色气泡（原型 .ct-tip）：hover 显示，复制成功后强制显示「已复制」。
struct TipBubble: View {
    let text: String
    let visible: Bool

    var body: some View {
        Text(text)
            .font(PanelToken.Typography.tip)
            .foregroundStyle(PanelToken.tooltipText)
            .lineLimit(1)
            .padding(.horizontal, PanelToken.Space.tipPadX)
            .padding(.vertical, PanelToken.Space.tipPadY)
            .background(PanelToken.tipBackground, in: RoundedRectangle(cornerRadius: PanelToken.Radius.tag))
            .tokenShadow(PanelToken.Shadow.tip)
            .fixedSize()
            // token `hexCopy.tooltipPlacement`：位于 HEX 上方 7px（原先 -29 ≈ 10px）；
            // 隐藏时下移 3px（原型 transform: translate(-50%, 3px)）。
            .offset(y: visible ? PanelToken.Space.tipOffsetShown : PanelToken.Space.tipOffsetHidden)
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.12), value: visible)
    }
}

/// 复制按钮：写剪贴板 → 图标变对勾、气泡显「已复制」1.4 秒（原型 doCopy）。
struct CopyIconButton: View {
    let text: String
    let tip: String
    var size: CGFloat = PanelToken.Size.copyButton

    @State private var hovering = false
    @State private var done = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        Button(action: copy) {
            Image(systemName: done ? "checkmark" : "doc.on.doc")
                .font(.system(size: PanelToken.Component.copyButton.iconSize))
                .foregroundStyle(hovering ? PanelToken.textPrimary : PanelToken.textSecondary)
                .frame(width: size, height: size)
                .background(
                    hovering ? PanelToken.buttonHover : PanelToken.fieldBackground,
                    in: RoundedRectangle(cornerRadius: PanelToken.Radius.button)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: PanelToken.Radius.button)
                        .strokeBorder(PanelToken.hairline, lineWidth: 1)
                )
                .overlay(alignment: .top) {
                    TipBubble(text: done ? L10n.tr("已复制") : tip, visible: hovering || done)
                }
                .contentShape(RoundedRectangle(cornerRadius: PanelToken.Radius.button))
        }
        .buttonStyle(PanelButtonStyle())
        .onHover { hovering = $0 }
        .onDisappear { resetTask?.cancel() }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        // 写入失败不给成功反馈（交接稿 §4：失败则无反馈）。
        let written = NSPasteboard.general.setString(text, forType: .string)
        done = written
        resetTask?.cancel()
        resetTask = Task {
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            done = false
        }
    }
}
