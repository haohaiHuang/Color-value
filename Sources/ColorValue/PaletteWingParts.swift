import SwiftUI

// MARK: - 色块格（角色 / 阶梯 / 和谐共用）

/// 单击复制 `#HEX`（1400ms「已复制 ✓」）；悬停显「填入」按钮（S7，原型 .cz-fill）；
/// 角色格：已修改点标 + 右键菜单（复制 HEX / 用当前取色填入 / 还原此角色）；
/// Primary 角标仅在对 Bg < 3:1 时出现、悬停 / 点标时隐藏（§5 ③）。
struct SwatchCell: View {
    @ObservedObject var model: PanelModel

    let key: String
    let hexText: String
    let color: ColorFormat.RGB
    let label: String
    let height: CGFloat
    let inlineLabel: Bool
    let warn: String?
    /// S4：色阶 / 和谐为只读参考色（writable=false → 无「填入」按钮、右键菜单不开）。
    var writable: Bool = true
    /// S7：角色格专属（填入 / 已修改点标 / 右键菜单）；色阶、和谐传 nil。
    var role: PaletteEngine.RoleKey? = nil
    /// 无障碍名（task-33）：角色格用表 role.* 的 {角色}（含当前 HEX），
    /// 色阶 / 和谐不传则回退可见 label（原型 refCell aria = label + hex）。
    var ariaName: String? = nil

    @State private var hovering = false
    /// 审计 D2：键盘 Tab 到「⋯」也显示；点完立刻清焦，避免此前「常驻显示」问题复发。
    @FocusState private var fillFocused: Bool

    /// 无障碍名底座（role.* {角色} 或可见 label）。
    private var aria: String { ariaName ?? label }

    private var tall: Bool { height > 30 }
    private var copied: Bool { model.copiedKey == "w-" + key }
    // 悬停显示；键盘聚焦仅在按过 Tab 后生效（防开面板首个可聚焦控件自动亮起）。
    private var fillVisible: Bool { hovering || (fillFocused && model.keyboardNav) }

    var body: some View {
        VStack(spacing: 0) {
            swatch
            if !inlineLabel {
                Text(label)
                    .font(PanelToken.Typography.roleName)
                    .foregroundStyle(PanelToken.textSecondary)
                    .lineLimit(1)
                    // 原型 .cr-name 左对齐；居中会让中文角色名看着错位。
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: PanelToken.Wing.roleName, alignment: .bottom)
            }
        }
    }

    private var swatch: some View {
        Button {
            model.copy("w-" + key, hexText)
        } label: {
            HStack(spacing: PanelToken.Wing.cellGap) {
                Text(copied ? L10n.tr("已复制 ✓") : hexText)
                    .font(PanelToken.Typography.swatchHex)
                    .kerning(PanelToken.Kern.swatchHex)
                    .monospacedDigit()
                    .foregroundStyle(PanelToken.liveInkIsWhite(color) ? PanelToken.liveInkLight : PanelToken.liveInkDark)
                    .lineLimit(1)
                if inlineLabel {
                    Text(label)
                        .font(PanelToken.Typography.ladderLabel)
                        .foregroundStyle(PanelToken.liveInkIsWhite(color) ? PanelToken.liveInkLight : PanelToken.liveInkDark)
                        .opacity(PanelToken.Component.swatch.ladderLabelOpacity)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, PanelToken.Space.scale6)
            .padding(.bottom, tall ? PanelToken.Space.scale6 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: tall ? .bottomLeading : .leading)
            .frame(height: height)
            .background(
                Color(color),
                in: RoundedRectangle(cornerRadius: PanelToken.Radius.preset)
            )
            .overlay(
                RoundedRectangle(cornerRadius: PanelToken.Radius.preset)
                    .strokeBorder(PanelToken.swatchHairline, lineWidth: 1)
            )
            .overlay(alignment: tall ? .topTrailing : .trailing) {
                if writable, let role { fillButton(role: role) }
            }
            .overlay(alignment: .topTrailing) { modifiedDot }
            .overlay(alignment: .topTrailing) { warnBadge }
            .contentShape(RoundedRectangle(cornerRadius: PanelToken.Radius.preset))
        }
        .buttonStyle(WingSwatchPressStyle())
        .contextMenu {
            if let role {
                Button {
                    model.copy("w-" + key, hexText)
                } label: {
                    Text(L10n.tr("复制 HEX"))
                }
                Button {
                    model.fill(role)
                } label: {
                    Text(L10n.tr("用当前取色填入"))
                }
                .disabled(model.fillDisabled(role))
                if model.isModified(model.mode, role) {
                    Button {
                        model.restore(role)
                    } label: {
                        Text(L10n.tr("还原此角色"))
                    }
                }
            }
        }
        .onHover {
            hovering = $0
            model.hoverColor = $0 ? color : nil
        }
        .accessibilityLabel(L10n.trf("%@ %@，单击复制", aria, hexText))
    }

    /// S7 色块操作按钮（真机反馈改版：悬停显「⋯」图标，点击弹列表）：
    /// 列表项 = 当前取色填入 / 恢复默认（禁用态各自置灰）。
    /// 小按钮带底色、按色块明暗取反差色（深色块上白底深点，浅色块上深底白点）。
    /// 不用 SwiftUI `Menu`：它的 label 不渲染自绘背景（真机实测底色丢失），
    /// 改 Button + AppKit `NSMenu`（原生列表，按钮样式自己画）。
    private func fillButton(role: PaletteEngine.RoleKey) -> some View {
        let fillOff = model.fillDisabled(role)
        let restoreOff = !model.isModified(model.mode, role)
        let inkWhite = PanelToken.liveInkIsWhite(color)
        let button = PanelToken.Component.fillButton.self
        let chipInk = inkWhite ? button.chipDark : button.chipLight
        let chipBg = inkWhite ? button.chipLight : button.chipDark
        return Button {
            fillFocused = false
            showActionMenu(role: role, fillOff: fillOff, restoreOff: restoreOff)
        } label: {
            Image(systemName: "ellipsis")
                .font(PanelToken.Component.fillButton.labelStyle)
                .foregroundStyle(chipInk.opacity(fillOff && restoreOff ? PanelToken.Component.fillButton.disabledOpacity : 1))
                .padding(.horizontal, button.chipPadX)
                .frame(height: button.height)
                .background(
                    RoundedRectangle(cornerRadius: button.radius)
                        .fill(chipBg.opacity(button.chipOpacity))
                )
                .shadow(
                    color: PanelToken.Shadow.ink.opacity(button.chipShadowOpacity),
                    radius: button.chipShadowRadius,
                    y: button.chipShadowY
                )
                .overlay {
                    if fillFocused {
                        RoundedRectangle(cornerRadius: PanelToken.Component.fillButton.radius)
                            .strokeBorder(
                                PanelToken.accent,
                                lineWidth: PanelToken.Component.fillButton.focusRingWidth
                            )
                            .padding(-PanelToken.Component.fillButton.focusRingOutset)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: PanelToken.Component.fillButton.radius))
        }
        .buttonStyle(.plain)
        // 只有进入键盘导航（按过 Tab）才可聚焦：否则新窗首焦会落在第一个「⋯」
        // （背景格），鼠标一悬停就带出蓝色焦点环，与其他格子不一致（真机反馈）。
        .focusable(model.keyboardNav)
        .focused($fillFocused)
        .help(
            fillOff
                ? L10n.tr("该角色即当前取色，无需填入")
                : L10n.trf(
                    "用当前取色 %@ 填入「%@」",
                    ColorFormat.hexString(model.pick), aria
                )
        )
        .padding(.trailing, PanelToken.Component.fillButton.right)
        // 短格垂直居中（overlay .trailing 已居中，再加 topShort 会把上边距顶大 → 真机反馈 1）；
        // 长格沿用 topTall 内缩。
        .padding(.top, tall ? PanelToken.Component.fillButton.topTall : 0)
        .opacity(fillVisible ? 1 : 0)
        .allowsHitTesting(fillVisible)
        .animation(.easeOut(duration: 0.12), value: fillVisible)
        .accessibilityLabel(L10n.trf("色块操作 %@", aria))
    }

    /// 原生弹出列表：当前取色填入 / 恢复默认（禁用项置灰）。
    private func showActionMenu(
        role: PaletteEngine.RoleKey, fillOff: Bool, restoreOff: Bool
    ) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let target = SwatchMenuTarget(model: model, role: role)
        let fill = NSMenuItem(
            title: L10n.tr("用当前取色填入"),
            action: #selector(SwatchMenuTarget.fillRole),
            keyEquivalent: ""
        )
        fill.target = target
        fill.isEnabled = !fillOff
        let restore = NSMenuItem(
            title: L10n.tr("恢复默认"),
            action: #selector(SwatchMenuTarget.restoreRole),
            keyEquivalent: ""
        )
        restore.target = target
        restore.isEnabled = !restoreOff
        menu.addItem(fill)
        menu.addItem(restore)
        // target 是弱引用：把桥对象挂到菜单上随菜单存活。
        objc_setAssociatedObject(menu, &swatchMenuKey, target, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    /// 已修改点标（原型 `.cz-dot`：8 圆点、accent、1.5px 面板色描边、
    /// top/right -3 外探；只在角色格、有 warn 时不显）。
    @ViewBuilder
    private var modifiedDot: some View {
        if let role, model.isModified(model.mode, role), warn == nil {
            Circle()
                .fill(PanelToken.Component.swatch.modifiedDot.color)
                .frame(
                    width: PanelToken.Component.swatch.modifiedDot.size,
                    height: PanelToken.Component.swatch.modifiedDot.size
                )
                .overlay {
                    Circle()
                        .strokeBorder(
                            PanelToken.Component.swatch.modifiedDot.ring,
                            lineWidth: PanelToken.Component.swatch.modifiedDot.strokeWidth
                        )
                }
                .offset(
                    x: -PanelToken.Component.swatch.modifiedDot.offset,
                    y: -PanelToken.Component.swatch.modifiedDot.offset
                )
                .allowsHitTesting(false)
                .accessibilityLabel(L10n.tr("已修改"))
        }
    }

    @ViewBuilder
    private var warnBadge: some View {
        if let warn, !fillVisible {
            Text("⚠ \(warn)")
                .font(PanelToken.Typography.warn)
                .foregroundStyle(PanelToken.Component.swatch.warnBadge.foreground)
                .lineLimit(1)
                .padding(.horizontal, PanelToken.Space.scale6)
                .frame(height: PanelToken.Wing.warn)
                .background(Capsule().fill(PanelToken.warnBadge))
                // 外圈 1.5px 展开翼底色（§5 ③）。
                .overlay {
                    Capsule()
                        .stroke(PanelToken.panelBackground, lineWidth: PanelToken.Wing.warnRing)
                        .padding(-PanelToken.Wing.warnRing / 2)
                }
                .offset(x: PanelToken.Wing.warnOffsetX, y: PanelToken.Wing.warnOffsetY)
        }
    }
}

/// 色块按下缩放 0.98（原型 `.cr-swb:active`）。
private struct WingSwatchPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

// MARK: - 导出按钮

struct ExportButton: View {
    @ObservedObject var model: PanelModel

    let key: String
    let title: String
    let text: String

    @State private var hovering = false

    private var done: Bool { model.copiedKey == key }

    var body: some View {
        Button {
            model.copy(key, text)
        } label: {
            HStack(spacing: PanelToken.Space.scale6) {
                Image(systemName: done ? "checkmark" : "square.on.square")
                    .font(PanelToken.Typography.iconSmall)
                Text(done ? L10n.tr("已复制") : title)
                    .font(PanelToken.Typography.exportBtn)
            }
            .foregroundStyle(
                done ? PanelToken.accent
                    : hovering ? PanelToken.textPrimary : PanelToken.textSecondary
            )
            .frame(maxWidth: .infinity)
            .frame(height: PanelToken.Wing.exportBtn)
            .background(
                hovering && !done ? PanelToken.buttonHover : PanelToken.fieldBackground,
                in: RoundedRectangle(cornerRadius: PanelToken.Radius.button)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PanelToken.Radius.button)
                    .strokeBorder(done ? PanelToken.accent : PanelToken.hairline, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: PanelToken.Radius.button))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// NSMenu 动作桥：菜单项 target（menu 生命周期内由 associated object 持有）。
@MainActor
private final class SwatchMenuTarget: NSObject {
    private let model: PanelModel
    private let role: PaletteEngine.RoleKey

    init(model: PanelModel, role: PaletteEngine.RoleKey) {
        self.model = model
        self.role = role
    }

    @objc func fillRole() { model.fill(role) }
    @objc func restoreRole() { model.restore(role) }
}

@MainActor private var swatchMenuKey: UInt8 = 0
