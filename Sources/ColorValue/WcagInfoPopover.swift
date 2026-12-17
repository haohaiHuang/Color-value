import SwiftUI

/// ⓘ 点击弹出的 WCAG 标准浮层（DESIGN-SPEC `info.*`，task-28）。
/// 300 宽贴面板内容左上（原型 `.cz-pop`）；点浮层外任意处关闭。
/// 对比度面板向下展开（`component.infoPopover.widthRule`）。
struct WcagInfoPopover: View {
    @Binding var isOpen: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            if isOpen {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { isOpen = false }
                popover
                    .padding(.top, PanelToken.Component.contrastPanel.topRow + PanelToken.Space.scale8)
            }
        }
    }

    private var popover: some View {
        VStack(alignment: .leading, spacing: PanelToken.Space.scale8) {
            Text(L10n.tr("WCAG 对比度标准"))
                .font(PanelToken.Typography.infoPopoverTitle)
                .foregroundStyle(PanelToken.textPrimary)
            headerRow
            tableRow(
                scene: L10n.tr("正文（常规 < 18pt 且粗体 < 14pt）"),
                aa: "4.5:1", aaa: "7:1"
            )
            tableRow(
                scene: L10n.tr("大字（常规 ≥ 18pt，或粗体 ≥ 14pt）"),
                aa: "3:1", aaa: "4.5:1"
            )
            tableRow(
                scene: L10n.tr("UI 组件、图形（图标、输入框边框、焦点环）"),
                aa: "3:1", aaa: "-"
            )
            Text(L10n.tr("WCAG 2.x 是网页和 App 无障碍的通用标准。AA 是大多数产品的合格线，AAA 是更严格的增强级。"))
                .font(PanelToken.Typography.infoPopoverTable)
                .foregroundStyle(PanelToken.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PanelToken.Component.infoPopover.padding)
        .frame(width: PanelToken.Size.infoPopover.width, alignment: .leading)
        // 浮层在 overlay 里拿不到理想高，会被压成单行截断（真机反馈「ⓘ 内容没显示全」）。
        .fixedSize(horizontal: false, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: PanelToken.Component.infoPopover.radius)
                .fill(PanelToken.panelBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Component.infoPopover.radius)
                .strokeBorder(PanelToken.hairline, lineWidth: 1)
        )
        .tokenShadow(PanelToken.Shadow.infoPopover)
    }

    /// 表头：场景 / AA / AAA（原型 thead）。
    private var headerRow: some View {
        HStack(alignment: .top, spacing: PanelToken.Space.scale6) {
            Text(L10n.tr("场景"))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("AA")
                .frame(width: 44, alignment: .trailing)
            Text("AAA")
                .frame(width: 44, alignment: .trailing)
        }
        .font(PanelToken.Typography.infoPopoverTable)
        .fontWeight(.semibold)
        .foregroundStyle(PanelToken.textPrimary)
        .padding(.bottom, PanelToken.Space.scale4)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(PanelToken.Component.infoPopover.headerLine)
                .frame(height: 1)
        }
    }

    private func tableRow(scene: String, aa: String, aaa: String) -> some View {
        HStack(alignment: .top, spacing: PanelToken.Space.scale6) {
            Text(scene)
                .font(PanelToken.Typography.infoPopoverTable)
                .foregroundStyle(PanelToken.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(aa)
                .font(PanelToken.Typography.infoPopoverTable)
                .foregroundStyle(PanelToken.textPrimary)
                .frame(width: 44, alignment: .trailing)
            Text(aaa)
                .font(PanelToken.Typography.infoPopoverTable)
                .foregroundStyle(PanelToken.textPrimary)
                .frame(width: 44, alignment: .trailing)
        }
    }
}
