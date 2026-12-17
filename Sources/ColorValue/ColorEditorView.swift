import AppKit
import SwiftUI

/// 编辑目标槽（原型 Target）。v1.1 主面板（S1）只编辑当前取色；
/// 前景 / 背景槽保留给展开翼写入与 task-28 对比度面板过渡。
enum EditorMode: String, CaseIterable, Identifiable {
    case pick, front, back
    var id: String { rawValue }
    var label: String {
        switch self {
        case .pick: L10n.tr("取色")
        case .front: L10n.tr("前景")
        case .back: L10n.tr("背景")
        }
    }
}

/// NSColorSampler 系统取样：面板「取色」按钮与顶栏右键「取色」共用。
/// 自带放大镜与系统级取色、无需录屏权限；覆盖全屏 Space（系统级浮层，
/// 不受本 app 窗口能否盖全屏影响，task-20 全屏变通方案）。
/// 取消（Esc / 点击未采样）时 completion 只复位 sampling；
/// 取样期间置 sampling，展开翼的 Esc / 收起监听让路（§4.2）。
enum SystemSample {
    @MainActor
    static func start(_ model: PanelModel, mode: EditorMode) {
        guard !model.sampling else { return }
        model.sampling = true
        NSColorSampler().show { sampled in
            Task { @MainActor in
                model.sampling = false
                guard let sampled, let rgb = rgb255(sampled) else { return }
                model.setSlot(mode, rgb)
            }
        }
    }

    private static func rgb255(_ nsColor: NSColor) -> ColorFormat.RGB? {
        guard let srgb = nsColor.usingColorSpace(.sRGB) else { return nil }
        return ColorFormat.RGB(
            Int((srgb.redComponent * 255).rounded()),
            Int((srgb.greenComponent * 255).rounded()),
            Int((srgb.blueComponent * 255).rounded())
        )
    }
}

/// §2–§5 编辑区（v1.1 S1）：实时色卡 → 标题行四入口（纯图标：
/// 对比度 / 配色参考 / 取色 / 设置）→ 常驻调色器（只编辑当前取色）
/// → 三行色值。前景 / 背景双列、主面板内对比度结果、底部色块（与实时
/// 色卡重复，task-27④）均已移除。
struct ColorEditorView: View {
    @ObservedObject var model: PanelModel
    var onToggleWing: () -> Void = {}
    /// task-32 S8：「设置」入口打开设置窗口（SettingsLink / 手动）。
    var onOpenSettings: () -> Void = {}

    @State private var entryHovering = false
    @FocusState private var entryFocused: Bool
    @FocusState private var contrastFocused: Bool

    private var pick: ColorFormat.RGB { model.pick }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 调色器常驻，实时取色恒随当前取色（悬停色优先，含展开翼色块）。
            LivePreviewView(
                // 编辑 HEX 期间不吃悬停预览色：预览/取消基准都是当前取色。
                color: model.hexEditing ? pick : (model.hoverColor ?? pick),
                targetLabel: nil,
                onSetColor: { model.setSlot(.pick, $0) },
                editing: $model.hexEditing
            )

            titleRow
            pickerArea
            pickGrid
        }
        .frame(width: PanelToken.Size.content, alignment: .center)
        // × / Esc 收起展开翼后，焦点回「配色参考」入口（交接稿 §4.2）。
        .onReceive(model.$refocusTick) { tick in
            guard tick > 0 else { return }
            // 审计 09：焦点回到「刚才收起的那块面板」对应的入口（此前一律给配色参考）。
            if model.refocusTarget == .contrast {
                contrastFocused = true
            } else {
                entryFocused = true
            }
        }
    }

    // MARK: - S1 标题行：四入口纯图标（用户拍板去文字，tooltip / 无障碍名保留）

    private var titleRow: some View {
        // 入口组间距 6（原型 §3.1）；去文字后无 EN 文案宽度冲突（图标无语言）。
        HStack(spacing: PanelToken.Component.titleRowButton.gap) {
            Spacer(minLength: PanelToken.Space.sm)

            TitleBarButton(
                icon: "circle.lefthalf.filled",
                help: L10n.tr("对比度"),
                focus: $contrastFocused
            ) {
                model.toggleAux(.contrast)
            }
            paletteEntry
            TitleBarButton(
                icon: "eyedropper",
                accent: true,
                // §12：标题行 EN 固定用「Pick color」（表 main.pick；en_overflow MAP），
                // 与取色槽 / 对比度面板的「Pick」区分上下文。
                help: L10n.tr("取色")
            ) {
                startSample()
            }
            TitleBarButton(icon: "gearshape", help: L10n.tr("设置")) {
                onOpenSettings()
            }
        }
        .frame(height: PanelToken.Size.titleRow)
        .padding(.top, PanelToken.Space.liveToTitle)
    }

    /// 「配色参考」入口（S1 辅助入口，24×24 纯图标）：开合展开翼；
    /// 收起后由 refocusTick 回焦到这里——键盘焦点只给它，故单独成件。
    private var paletteEntry: some View {
        Button {
            onToggleWing()
        } label: {
            Image(systemName: "paintpalette")
                .font(.system(size: PanelToken.Component.titleRowButton.icon))
                .foregroundStyle(
                    entryHovering ? PanelToken.Component.titleRowButton.hoverForeground
                        : PanelToken.Component.titleRowButton.foreground
                )
                .frame(
                    width: PanelToken.Component.titleRowButton.settingsSize,
                    height: PanelToken.Component.titleRowButton.height
                )
            .background(
                entryHovering ? PanelToken.Component.titleRowButton.hoverBackground
                    : PanelToken.Component.titleRowButton.background,
                in: RoundedRectangle(cornerRadius: PanelToken.Component.titleRowButton.radius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: PanelToken.Component.titleRowButton.radius)
                    .strokeBorder(PanelToken.Component.titleRowButton.border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: PanelToken.Component.titleRowButton.radius))
        }
        .buttonStyle(PanelButtonStyle(cornerRadius: PanelToken.Component.titleRowButton.radius))
        .onHover { entryHovering = $0 }
        .focusable()
        .focused($entryFocused)
        .focusEffectDisabled(true)
        .help(L10n.tr(model.wingOpen ? "收起配色参考" : "配色参考"))
        .accessibilityLabel(L10n.tr("配色参考"))
    }

    // MARK: - S1 调色器（常驻，只编辑当前取色）

    private var pickerArea: some View {
        ColorPickerPanel(
            targetColor: pick,
            onSetColor: { model.setSlot(.pick, $0) },
            hoverPreset: $model.hoverColor
        )
        .padding(.top, PanelToken.Space.pickerTop)
        .frame(
            height: PanelToken.Size.pickerHeight + PanelToken.Space.pickerTop,
            alignment: .top
        )
    }

    // MARK: - 色值行（task-32 S8：顺序 / 勾选跟设置）

    private var pickGrid: some View {
        // 8 格式按 `enabledFormats` 顺序渲染；HEX 默认不勾选但固定在实时色卡；
        // 没有可复制写法的格式无行（当前 8 格都有）。
        VStack(spacing: PanelToken.Space.rowGap) {
            ForEach(model.enabledFormats, id: \.self) { key in
                if !ColorFormat.copyString(key, pick).isEmpty {
                    valueRow(
                        ColorFormat.formatName(key),
                        value: ColorFormat.valueString(key, pick),
                        copy: ColorFormat.copyString(key, pick)
                    )
                }
            }
        }
        .padding(.top, PanelToken.Space.pickerToValues)
    }

    private func valueRow(_ label: String, value: String, copy: String) -> some View {
        HStack(spacing: PanelToken.Space.copyGap) {
            HStack(spacing: PanelToken.Space.sm) {
                Text(label)
                    .font(PanelToken.Typography.valueLabel)
                    .kerning(PanelToken.Kern.valueLabel)
                    .foregroundStyle(PanelToken.textTertiary)
                    .lineLimit(1)
                    .frame(width: PanelToken.Size.valueLabelWidth, alignment: .leading)
                Text(value)
                    .font(PanelToken.Typography.valueText)
                    .monospacedDigit()
                    .foregroundStyle(PanelToken.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PanelToken.Space.fieldPadX)
            .frame(height: PanelToken.Size.valueRow)
            .background(
                PanelToken.fieldBackground,
                in: RoundedRectangle(cornerRadius: PanelToken.Radius.field)
            )
            .overlay(
                RoundedRectangle(cornerRadius: PanelToken.Radius.field)
                    .strokeBorder(PanelToken.hairline, lineWidth: 1)
            )

            CopyIconButton(text: copy, tip: L10n.trf("复制 %@", label))
        }
        .frame(height: PanelToken.Size.valueRow)
    }

    // MARK: - 系统取色

    /// NSColorSampler 取样（交接稿 §2.1），与顶栏右键「取色」共用 SystemSample。
    private func startSample() {
        SystemSample.start(model, mode: .pick)
    }

    // MARK: - 公共小件
}

// MARK: - S1 标题行按钮

/// S1 四入口：24×24 纯图标（用户拍板去文字，hover tooltip / 无障碍名保留）；
/// hover 走 hoverBackground / hoverForeground；「取色」图标用强调色（pickForeground）。
private struct TitleBarButton: View {
    let icon: String
    var accent = false
    var help: String = ""
    /// 可选焦点绑定（收起面板后把键盘焦点还给入口，审计 09）。
    var focus: FocusState<Bool>.Binding? = nil
    let action: () -> Void

    @State private var hovering = false

    @ViewBuilder
    private var focusableBody: some View {
        if let focus {
            buttonBody.focusable().focused(focus).focusEffectDisabled(true)
        } else {
            buttonBody
        }
    }

    var body: some View {
        focusableBody
    }

    private var buttonBody: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: PanelToken.Component.titleRowButton.icon))
                .foregroundStyle(
                    accent ? PanelToken.Component.titleRowButton.pickForeground
                        : hovering ? PanelToken.Component.titleRowButton.hoverForeground
                        : PanelToken.Component.titleRowButton.foreground
                )
                .frame(
                    width: PanelToken.Component.titleRowButton.settingsSize,
                    height: PanelToken.Component.titleRowButton.height
                )
                .background(
                    hovering ? PanelToken.Component.titleRowButton.hoverBackground
                        : PanelToken.Component.titleRowButton.background,
                    in: RoundedRectangle(cornerRadius: PanelToken.Component.titleRowButton.radius)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: PanelToken.Component.titleRowButton.radius)
                        .strokeBorder(PanelToken.Component.titleRowButton.border, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: PanelToken.Component.titleRowButton.radius))
        }
        .buttonStyle(PanelButtonStyle(cornerRadius: PanelToken.Component.titleRowButton.radius))
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}
