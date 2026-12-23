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
    static func start(_ model: PanelModel, mode: EditorMode, onPick: (@MainActor (ColorFormat.RGB) -> Void)? = nil) {
        guard !model.sampling else { return }
        model.sampling = true
        NSColorSampler().show { sampled in
            Task { @MainActor in
                model.sampling = false
                guard let sampled, let rgb = rgb255(sampled) else { return }
                model.setSlot(mode, rgb)
                onPick?(rgb)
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

/// 顶栏、实时色卡、常驻调色器和可选格式行。
struct ColorEditorView: View {
    @ObservedObject var model: PanelModel
    var onToggleWing: () -> Void = {}
    /// task-32 S8：「设置」入口打开设置窗口（SettingsLink / 手动）。
    var onOpenSettings: () -> Void = {}

    @FocusState private var entryFocused: Bool
    @FocusState private var contrastFocused: Bool

    private var pick: ColorFormat.RGB { model.pick }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleRow
            // 调色器常驻，实时取色恒随当前取色（悬停色优先，含展开翼色块）。
            LivePreviewView(
                // 编辑 HEX 期间不吃悬停预览色：预览/取消基准都是当前取色。
                color: model.hexEditing ? pick : (model.hoverColor ?? pick),
                targetLabel: nil,
                onSetColor: { model.setSlot(.pick, $0) },
                editing: $model.hexEditing
            )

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

    // MARK: - 品牌与四个图标入口

    private var titleRow: some View {
        HStack(spacing: PanelToken.Component.titleRowButton.gap) {
            BrandTitle(language: model.language)
            Button(action: ColorValueApp.showStudio) {
                Text("Studio")
                    .font(PanelToken.Typography.pickButton)
                    .foregroundStyle(PanelToken.textSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, PanelToken.Space.scale8)
                    .frame(height: PanelToken.Size.titleRow - PanelToken.Space.scale4)
                    .overlay {
                        RoundedRectangle(cornerRadius: PanelToken.Radius.button)
                            .strokeBorder(PanelToken.controlEdge)
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(PanelButtonStyle())
            .help(L10n.tr("打开 Studio"))
            Spacer(minLength: PanelToken.Space.scale4)
            TitleBarButton(
                icon: "circle.lefthalf.filled", selected: model.aux == .contrast,
                help: L10n.tr("对比度"), focus: $contrastFocused
            ) {
                model.toggleAux(.contrast)
            }
            TitleBarButton(
                icon: "paintpalette", selected: model.aux == .palette,
                help: L10n.tr(model.aux == .palette ? "收起配色参考" : "配色参考"),
                focus: $entryFocused, action: onToggleWing
            )
            TitleBarButton(icon: "eyedropper", help: L10n.tr("取色")) {
                startSample()
            }
            TitleBarButton(icon: "gearshape", help: L10n.tr("设置"), action: onOpenSettings)
        }
        .padding(.top, PanelToken.Space.scale2)
        .padding(.bottom, PanelToken.Space.scale10)
        .overlay(alignment: .bottom) {
            Rectangle().fill(PanelToken.hairline).frame(height: 1)
                .padding(.horizontal, -PanelToken.Size.panelPad)
        }
        .padding(.bottom, PanelToken.Space.scale16)
    }

    // MARK: - S1 调色器（常驻，只编辑当前取色）

    private var pickerArea: some View {
        ColorPickerPanel(
            targetColor: pick,
            onSetColor: { model.setSlot(.pick, $0) },
            hoverPreset: $model.hoverColor
        )
        .padding(.top, PanelToken.Space.scale16)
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
        .overlay(alignment: .top) {
            Rectangle().fill(PanelToken.hairline).frame(height: 1)
        }
        .padding(.top, PanelToken.Space.scale16)
    }

    private func valueRow(_ label: String, value: String, copy: String) -> some View {
        HStack(spacing: PanelToken.Space.scale8) {
            Text(label)
                .font(PanelToken.Typography.valueLabel)
                .kerning(PanelToken.Kern.valueLabel)
                .foregroundStyle(PanelToken.textTertiary)
                .frame(width: PanelToken.Size.valueLabelWidth, alignment: .leading)
            Text(value)
                .font(PanelToken.Typography.valueText)
                .monospacedDigit()
                .foregroundStyle(PanelToken.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            CopyIconButton(text: copy, tip: L10n.trf("复制 %@", label))
                .fixedSize()
        }
        .padding(.leading, PanelToken.Space.fieldPadX)
        .frame(height: PanelToken.Size.valueRow)
        .background(PanelToken.fieldBackground, in: RoundedRectangle(cornerRadius: PanelToken.Radius.field))
        .overlay {
            RoundedRectangle(cornerRadius: PanelToken.Radius.field)
                .strokeBorder(PanelToken.hairline, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    // MARK: - 系统取色

    /// NSColorSampler 取样（交接稿 §2.1），与顶栏右键「取色」共用 SystemSample。
    private func startSample() {
        SystemSample.start(model, mode: .pick)
    }
}

private struct BrandTitle: View {
    let language: String
    private static let mark = NSImage(named: "ColorMark.svg")
    private static let title = NSImage(named: "ColorTitle.svg")

    var body: some View {
        HStack(spacing: PanelToken.Space.scale8) {
            if let mark = Self.mark {
                Image(nsImage: mark).resizable().scaledToFit()
                    .frame(width: PanelToken.Size.brandMark, height: PanelToken.Size.brandMark)
            }
            if language != "en", let title = Self.title {
                Image(nsImage: title).renderingMode(.template).resizable().scaledToFit()
                    .frame(height: PanelToken.Size.brandTitle)
            } else {
                Text(L10n.translateMenu("拾色")).font(PanelToken.Typography.brand)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .foregroundStyle(PanelToken.textPrimary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.translateMenu("拾色"))
    }
}

private struct TitleBarButton: View {
    let icon: String
    var selected = false
    let help: String
    /// 可选焦点绑定（收起面板后把键盘焦点还给入口，审计 09）。
    var focus: FocusState<Bool>.Binding? = nil
    let action: () -> Void

    @State private var hovering = false

    @ViewBuilder
    var body: some View {
        if let focus {
            buttonBody.focusable().focused(focus).focusEffectDisabled(true)
        } else {
            buttonBody
        }
    }

    private var buttonBody: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: PanelToken.Component.titleRowButton.icon))
                .foregroundStyle(PanelToken.textSecondary)
                .frame(width: PanelToken.Size.titleRow, height: PanelToken.Size.titleRow)
                .background(
                    selected ? PanelToken.buttonPressed : hovering ? PanelToken.buttonHover : .clear,
                    in: RoundedRectangle(cornerRadius: PanelToken.Radius.button)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelButtonStyle())
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
