import SwiftUI

// MARK: - 风格下拉（S3：源行触发器 + 面板根层浮层）

/// 预设来源时源行右侧的风格下拉触发器（原型 `.cz-ddbtn`）。
struct StyleDropdownTrigger: View {
    @ObservedObject var model: PanelModel
    @State private var hovering = false

    var body: some View {
        Button {
            model.styleOpen.toggle()
        } label: {
            HStack(spacing: PanelToken.Space.scale4) {
                Text(L10n.tr(model.style.name))
                    .font(PanelToken.Component.dropdown.textStyle)
                    .foregroundStyle(PanelToken.Component.dropdown.triggerForeground)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: PanelToken.Component.dropdown.iconSize, weight: .semibold))
                    .foregroundStyle(PanelToken.textSecondary)
            }
            .padding(.leading, PanelToken.Space.scale10)
            .padding(.trailing, PanelToken.Space.scale8)
            .frame(height: PanelToken.Size.dropdown.triggerHeight)
            .background(
                RoundedRectangle(cornerRadius: PanelToken.Radius.dropdownTrigger)
                    .fill(hovering ? PanelToken.buttonHover : PanelToken.Component.dropdown.triggerBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: PanelToken.Radius.dropdownTrigger)
                    .strokeBorder(PanelToken.Component.dropdown.triggerBorder, lineWidth: 1)
            )
            .tokenShadow(PanelToken.Shadow.dropdownTrigger)
            .contentShape(RoundedRectangle(cornerRadius: PanelToken.Radius.dropdownTrigger))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(L10n.trf("风格：%@", L10n.tr(model.style.name)))
        .accessibilityLabel(L10n.trf("风格：%@", L10n.tr(model.style.name)))
    }
}

/// 面板根层的风格下拉浮层（原型 `.cz-ddmenu`：右对齐 trigger、向下 4px）。
/// 渲染在面板根层（而非源行内），避免被下方色块区盖住。
struct StyleDropdownMenu: View {
    let style: PaletteEngine.Style
    let onSelect: (PaletteEngine.Style) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(PaletteEngine.Style.all) { entry in
                StyleDropdownItem(entry: entry, selected: style == entry) {
                    onSelect(entry)
                }
            }
        }
        .padding(PanelToken.Component.dropdown.menuPadding)
        .frame(width: PanelToken.Component.dropdown.menuWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: PanelToken.Component.dropdown.menuRadius)
                .fill(PanelToken.Component.dropdown.menuBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Component.dropdown.menuRadius)
                .strokeBorder(PanelToken.Component.dropdown.menuBorder, lineWidth: 1)
        )
        .tokenShadow(PanelToken.Shadow.dropdownMenu)
    }
}

private struct StyleDropdownItem: View {
    let entry: PaletteEngine.Style
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: PanelToken.Space.scale4) {
                Text(L10n.tr(entry.name))
                    .font(PanelToken.Component.dropdown.textStyle)
                    .foregroundStyle(PanelToken.Component.dropdown.itemForeground)
                    .lineLimit(1)
                Spacer(minLength: PanelToken.Space.scale4)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: PanelToken.Component.dropdown.iconSize, weight: .semibold))
                        .foregroundStyle(PanelToken.Component.dropdown.checkColor)
                }
            }
            .padding(.horizontal, PanelToken.Space.scale8)
            .frame(
                width: PanelToken.Component.dropdown.menuWidth
                    - PanelToken.Component.dropdown.menuPadding * 2,
                height: PanelToken.Component.dropdown.itemHeight
            )
            .background(
                RoundedRectangle(cornerRadius: PanelToken.Component.dropdown.itemRadius)
                    .fill(hovering ? PanelToken.Component.dropdown.itemHoverBackground : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}


