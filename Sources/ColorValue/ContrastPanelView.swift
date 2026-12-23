import SwiftUI

/// §2 对比度检查（DESIGN-SPEC S2，task-28；真机反馈后改版）：
/// 顶行「对比度检查 ⓘ … ×」→ 前景色 / 背景色两个颜色设置项（各带〔用当前取色〕，无吸管）
/// → 对白 / 对黑 / 对背景色三行（单色块样张、比值、正文 AA/AAA、大字 AA/AAA、图形 3:1）
/// → 结论行 → 样张区。
/// 前景色 / 背景色 = `model.front` / `model.back`（初始值为主面板默认取色 / 纯白）。
struct ContrastPanelView: View {
    @ObservedObject var model: PanelModel

    /// 前景 / 背景输入草稿：非 nil 时输入框显示草稿；回车清空回退到已提交色。
    @State private var fgDraft: String?
    @State private var bgDraft: String?
    @FocusState private var focusedField: EditorMode?

    private var front: ColorFormat.RGB { model.front }
    private var back: ColorFormat.RGB { model.back }

    private let white = ColorFormat.RGB(255, 255, 255)
    private let black = ColorFormat.RGB(0, 0, 0)

    var body: some View {
        // §6 封顶时中区可滚动；未封顶时内容自然高（顶行与样张不滚）。
        let middle = VStack(alignment: .leading, spacing: PanelToken.Space.rowGap) {
            contrastRow(title: L10n.tr("对白"), bg: white)
            contrastRow(title: L10n.tr("对黑"), bg: black)
            contrastRow(title: L10n.tr("对背景色"), bg: back)
        }
        .padding(.top, PanelToken.Space.scale10)
        let capped = PanelModel.isHeightCapped(model.renderAux)
        return VStack(alignment: .leading, spacing: 0) {
            topRow
            if capped {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        settings
                            .padding(.top, PanelToken.Space.scale10)
                        middle
                        sample
                            .padding(.top, PanelToken.Space.scale10)
                    }
                }
            } else {
                settings
                    .padding(.top, PanelToken.Space.scale10)
                middle
                sample
                    .padding(.top, PanelToken.Space.scale10)
            }
        }
        .padding(PanelToken.Size.attachedPanel.padding)
        // §3：面板高 H = max(主面板内容高, 自然高)（封顶时即屏幕可视高）。
        .frame(
            width: PanelToken.Size.attachedPanel.width,
            height: PanelModel.targetContentHeight(aux: model.renderAux),
            alignment: .top
        )
        .background(
            RoundedRectangle(cornerRadius: PanelToken.Component.contrastPanel.row.radius)
                .fill(PanelToken.panelBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Component.contrastPanel.row.radius)
                .strokeBorder(PanelToken.wingRing, lineWidth: 1)
        )
        .overlay(alignment: .topLeading) { infoLayer }
        // 失焦清草稿回退到已提交色（非法 HEX 的红边不会常驻）。
        .onChange(of: focusedField) { _, now in
            if now != .front { fgDraft = nil }
            if now != .back { bgDraft = nil }
        }
        // 点去主面板等「本窗失 key」也算失焦（SwiftUI 焦点仍在字段里，上面那条不触发）。
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
            guard let window = note.object as? NSWindow,
                  !window.styleMask.contains(.titled) else { return }
            fgDraft = nil
            bgDraft = nil
            focusedField = nil
        }
    }

    // MARK: - 顶行

    private var topRow: some View {
        HStack(alignment: .center, spacing: PanelToken.Space.scale6) {
            Text(L10n.tr("对比度检查"))
                .font(PanelToken.Component.contrastPanel.titleStyle)
                .foregroundStyle(PanelToken.textPrimary)
            infoButton
            Spacer(minLength: 0)
            closeButton
        }
        .frame(height: PanelToken.Component.contrastPanel.topRow)
    }

    /// ⓘ：悬停系统 tooltip（`info.tooltip`），点击开合 WCAG 标准浮层。
    private var infoButton: some View {
        Button {
            model.infoOpen.toggle()
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: PanelToken.Component.contrastPanel.iconSize))
                .foregroundStyle(
                    model.infoOpen ? PanelToken.textPrimary : PanelToken.textSecondary
                )
                .frame(width: 20, height: 20)
                .background(
                    model.infoOpen ? PanelToken.buttonHover : Color.clear,
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(L10n.tr("AA / AAA：WCAG 对比度等级，点击查看标准表"))
        .accessibilityLabel(L10n.tr("WCAG 标准说明"))
    }

    private var closeButton: some View {
        Button {
            model.closeWing(refocus: true)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: PanelToken.Component.contrastPanel.iconSize))
                .foregroundStyle(PanelToken.textSecondary)
                .frame(
                    width: PanelToken.Component.attachedPanel.closeButton,
                    height: PanelToken.Component.attachedPanel.closeButton
                )
                .contentShape(RoundedRectangle(cornerRadius: PanelToken.Radius.titleRowButton))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.tr("关闭面板"))
    }

    // MARK: - 前景色 / 背景色设置项

    private var settings: some View {
        VStack(spacing: PanelToken.Space.rowGap) {
            colorSetting(
                title: L10n.tr("前景色"),
                a11y: L10n.tr("前景色 HEX"),
                slot: .front,
                color: front,
                draft: $fgDraft
            )
            colorSetting(
                title: L10n.tr("背景色"),
                a11y: L10n.tr("背景色 HEX"),
                slot: .back,
                color: back,
                draft: $bgDraft
            )
        }
    }

    /// 一个颜色设置项：色块 + 名称 + HEX 输入（非法红边，边打边提交）+〔用当前取色〕。
    private func colorSetting(
        title: String,
        a11y: String,
        slot: EditorMode,
        color: ColorFormat.RGB,
        draft: Binding<String?>
    ) -> some View {
        let shown = draft.wrappedValue ?? String(ColorFormat.hexString(color).dropFirst())
        let bad = draft.wrappedValue.map { ColorFormat.parseHex($0) == nil } ?? false
        return HStack(spacing: PanelToken.Space.scale8) {
            colorSwatch(color)
            Text(title)
                .font(PanelToken.Typography.refNote)
                .foregroundStyle(PanelToken.textSecondary)
                .fixedSize()
            HStack(spacing: PanelToken.Space.scale4) {
                Text("#")
                    .font(PanelToken.Typography.rowBgHex)
                    .foregroundStyle(PanelToken.textTertiary)
                TextField("", text: Binding(
                    get: { shown },
                    set: { newValue in
                        draft.wrappedValue = newValue
                        if let rgb = ColorFormat.parseHex(newValue) {
                            model.commitSlot(slot, rgb)
                        }
                    }
                ))
                .accessibilityLabel(a11y)
                .font(PanelToken.Typography.rowBgHex)
                .foregroundStyle(PanelToken.textPrimary)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.leading)
                .onSubmit { draft.wrappedValue = nil }
                .focused($focusedField, equals: slot)
            }
            .padding(.horizontal, PanelToken.Space.scale8)
            .frame(maxWidth: .infinity)
            .frame(height: PanelToken.Component.contrastPanel.colorSetting.swatch)
            .background(PanelToken.fieldBackground, in: RoundedRectangle(cornerRadius: PanelToken.Radius.field))
            .overlay {
                RoundedRectangle(cornerRadius: PanelToken.Radius.field)
                    .strokeBorder(bad ? PanelToken.invalidBorder : PanelToken.controlEdge, lineWidth: 1)
                    .allowsHitTesting(false)
            }
            Button {
                draft.wrappedValue = nil
                model.commitSlot(slot, model.pick)
            } label: {
                Text(L10n.tr("用当前取色"))
                    .font(PanelToken.Typography.pickButton)
                    .foregroundStyle(PanelToken.textPrimary)
                    .fixedSize()
                    .padding(.horizontal, PanelToken.Space.scale8)
                    .frame(height: PanelToken.Component.contrastPanel.colorSetting.swatch)
                    .background(
                        RoundedRectangle(cornerRadius: PanelToken.Radius.titleRowButton)
                            .fill(PanelToken.fieldBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: PanelToken.Radius.titleRowButton)
                            .strokeBorder(PanelToken.hairline, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: PanelToken.Radius.titleRowButton))
            }
            .buttonStyle(PanelButtonStyle())
            .help(L10n.tr("用当前取色"))
        }
    }

    private func colorSwatch(_ color: ColorFormat.RGB) -> some View {
        typealias Setting = PanelToken.Component.contrastPanel.colorSetting
        return RoundedRectangle(cornerRadius: Setting.swatchRadius)
            .fill(Color(color))
            .frame(width: Setting.swatch, height: Setting.swatch)
            .overlay(
                RoundedRectangle(cornerRadius: Setting.swatchRadius)
                    .strokeBorder(PanelToken.hairline, lineWidth: 1)
            )
    }

    // MARK: - 三行对比

    private func contrastRow(title: String, bg: ColorFormat.RGB) -> some View {
        let result = Contrast.evaluate(fg: front, bg: bg)
        return HStack(alignment: .center, spacing: PanelToken.Space.scale10) {
            ContrastRowBits.sample(fg: front, bg: bg)
            VStack(alignment: .leading, spacing: PanelToken.Space.scale4) {
                HStack(alignment: .firstTextBaseline, spacing: PanelToken.Space.scale8) {
                    (Text(title) + Text(" ") + Text(ColorFormat.hexString(bg)))
                        .font(PanelToken.Typography.sectionTitle)
                        .foregroundStyle(PanelToken.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: PanelToken.Space.scale4)
                    Text(Contrast.ratioText(result))
                        .font(PanelToken.Typography.contrastNum)
                        .fixedSize()
                        .foregroundStyle(PanelToken.textPrimary)
                }
                ContrastRowBits.grades(result.ratio)
            }
        }
        .padding(.horizontal, PanelToken.Space.scale12)
        .padding(.vertical, PanelToken.Space.scale12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: PanelToken.Component.contrastPanel.row.radius)
                .fill(PanelToken.Component.contrastPanel.row.background)
        )
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Component.contrastPanel.row.radius)
                .strokeBorder(PanelToken.hairline, lineWidth: 1)
        )
    }

    // MARK: - 样张区

    /// 样张区：18pt / 14pt × 400 / 600 四种字重，背景 = 背景色、前景 = 前景色。
    /// 每行按视觉四等分格（名称 / 字号 / 字重 / 对比度），各格内左对齐（不画分割线）。
    private var sample: some View {
        let ratio = Contrast.ratioText(Contrast.evaluate(fg: front, bg: back))
        return VStack(alignment: .leading, spacing: PanelToken.Space.scale12) {
            sampleRow(L10n.tr("大字样张"), size: "18pt", weight: "400",
                      ratio: ratio, font: PanelToken.Typography.sampleLargeRegular)
            sampleRow(L10n.tr("大字样张"), size: "18pt", weight: "600",
                      ratio: ratio, font: PanelToken.Typography.sampleLargeSemibold)
            sampleRow(L10n.tr("正文样张"), size: "14pt", weight: "400",
                      ratio: ratio, font: PanelToken.Typography.sampleBodyRegular)
            sampleRow(L10n.tr("正文样张"), size: "14pt", weight: "600",
                      ratio: ratio, font: PanelToken.Typography.sampleBodySemibold)
        }
        .foregroundStyle(Color(front))
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: PanelToken.Component.contrastPanel.sample.minHeight)
        .padding(.horizontal, PanelToken.Space.scale12)
        .padding(.vertical, PanelToken.Space.scale12)
        .background(
            RoundedRectangle(cornerRadius: PanelToken.Component.contrastPanel.row.radius)
                .fill(Color(back))
        )
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Component.contrastPanel.row.radius)
                .strokeBorder(PanelToken.hairline, lineWidth: 1)
        )
        .clipped()
    }

    private func sampleRow(
        _ name: String, size: String, weight: String, ratio: String, font: Font
    ) -> some View {
        HStack(spacing: 0) {
            cell(name, .leading)
            cell(size, .trailing)
            cell(weight, .trailing)
            cell(ratio, .trailing)
        }
        .font(font)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    /// 视觉四等分格的单格：等宽（无分割线）；名称格左对齐，字号 / 字重 / 对比度右对齐。
    private func cell(_ text: String, _ alignment: Alignment) -> some View {
        Text(text)
            .frame(maxWidth: .infinity, alignment: alignment)
    }

    // MARK: - WCAG 标准浮层（ⓘ 点击）

    /// 浮层：300 宽，贴左上（原型 cz-pop）；点外部关闭。
    private var infoLayer: some View {
        WcagInfoPopover(isOpen: $model.infoOpen)
    }
}
