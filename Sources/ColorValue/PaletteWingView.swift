import SwiftUI

// MARK: - Toast 过渡（§5：透明度 + 上移 6px，0.16s）

/// 出现 / 消失均为透明度 + 上移 6px（交接稿 §5 Toast 动效）。
private struct ToastTransition: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .opacity(phase == .identity ? 1 : 0)
            .offset(y: phase == .identity ? 0 : PanelToken.Motion.toastSlide)
    }
}

// MARK: - 分段控件

struct WingSegmentOption<Option: Hashable>: Identifiable {
    let value: Option
    let label: String
    var id: Option { value }
}

/// 配色面板和设置共用的紧凑分段，选中项圆角随外框内缩。
struct WingSegment<Option: Hashable>: View {
    let options: [WingSegmentOption<Option>]
    let selection: Option
    var padX: CGFloat = PanelToken.Wing.segPadX
    let onSelect: (Option) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                Button {
                    onSelect(option.value)
                } label: {
                    Text(option.label)
                        .font(PanelToken.Typography.wingSegment)
                        .foregroundStyle(
                            selection == option.value
                                ? PanelToken.onAccent : PanelToken.textSecondary
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, padX)
                        .frame(height: PanelToken.Wing.segHeight)
                        .background {
                            if selection == option.value {
                                RoundedRectangle(cornerRadius: PanelToken.Component.segmented.itemRadius)
                                    .fill(PanelToken.accent)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option.value ? .isSelected : [])
            }
        }
        .padding(PanelToken.Space.scale2)
        .background(
            RoundedRectangle(cornerRadius: PanelToken.Component.segmented.radius)
                .fill(PanelToken.fieldBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Component.segmented.radius)
                .strokeBorder(PanelToken.controlEdge, lineWidth: 1)
        )
    }
}

// MARK: - 展开翼主体

/// 配色参考展开翼 352×600（交接稿 §5 六段）。
/// 颜色不落状态：12 角色每次由「来源 + 明 / 暗」当场计算。
struct PaletteWingView: View {
    @ObservedObject var model: PanelModel

    @State private var closeHovering = false

    var body: some View {
        let capped = PanelModel.isHeightCapped(model.renderAux)
        let inner = VStack(alignment: .leading, spacing: 0) {
            topRow
                .frame(height: PanelToken.Wing.topRow)
                .padding(.top, PanelToken.Wing.pad)
            if model.perspective == .roles {
                sourceRow
                    .frame(height: PanelToken.Wing.sourceRow)
                    .padding(.top, PanelToken.Wing.gapAfterTopRow)
                swatchArea
                    .frame(height: PanelToken.Wing.swatchArea, alignment: .top)
                    .padding(.top, PanelToken.Wing.gapBetween)
                MiniPreviewSection(model: model)
                    .frame(height: PanelToken.Wing.preview)
                    .padding(.top, PanelToken.Wing.gapBetween)
                ReadabilitySection(model: model)
                    .frame(height: PanelToken.Wing.checks)
                    .padding(.top, PanelToken.Wing.gapBetween)
                exportRow
                    .frame(height: PanelToken.Wing.exportRow)
                    .padding(.top, PanelToken.Wing.gapBetween)
            } else {
                // 真机反馈：色阶 / 和谐不要来源行、范例图、自检与导出按钮，色块区撑满剩余高度。
                referenceArea
                    .padding(.top, PanelToken.Wing.gapBetween)
                refNote
                    .padding(.top, PanelToken.Size.palette.refNote)
            }
        }
        .padding(.horizontal, PanelToken.Wing.pad)
        .padding(.bottom, PanelToken.Wing.pad)
        return Group {
            // 审计 10：小可视区封顶后内容超出 → 面板整体可滚动，底部导出 / 说明仍可达。
            if capped {
                ScrollView(.vertical) { inner }
            } else {
                inner
            }
        }
        // §3 高度联动：随 renderAux 长高（与 AuxRootView 外层 frame 同值，确定尺寸）。
        .frame(
            width: PanelToken.Wing.width,
            height: PanelModel.targetContentHeight(aux: model.renderAux),
            alignment: .top
        )
        .overlay(alignment: .bottom) { toastLayer.padding(.bottom, PanelToken.Component.undoToast.bottom) }
        // S3 风格下拉：浮层在面板根层定位（不随内容裁切，原型 .cz-dd 脱离文档流）。
        .overlay {
            if model.styleOpen && model.source == .preset {
                ZStack(alignment: .topTrailing) {
                    // 点面板任意处关下拉（原型 pointerdown 捕获）。
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { model.styleOpen = false }
                    StyleDropdownMenu(
                        style: model.style,
                        onSelect: { model.changeStyle($0) }
                    )
                    // trigger 顶 = pad16 + topRow28 + gap10 = 54；+ 28 + 4 = 86。
                    .padding(.top, PanelToken.Wing.pad + PanelToken.Wing.topRow
                        + PanelToken.Wing.gapAfterTopRow
                        + PanelToken.Component.dropdown.triggerHeight
                        + PanelToken.Component.dropdown.menuOffset)
                    .padding(.trailing, PanelToken.Wing.pad)
                }
            }
        }
        // 原型 .cr-wing overflow:hidden：菜单伸出左缘的部分按认可版原样裁切（§5 已知问题）。
        .clipShape(RoundedRectangle(cornerRadius: PanelToken.Wing.radius))
        .background(
            RoundedRectangle(cornerRadius: PanelToken.Wing.radius)
                .fill(PanelToken.panelBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Wing.radius)
                .strokeBorder(PanelToken.wingRing, lineWidth: 1)
        )
    }

    // MARK: - ① 顶行：一级页签 + 明暗 + 关闭（S3）

    private var topRow: some View {
        HStack(spacing: PanelToken.Space.scale4) {
            WingSegment(
                options: [
                    WingSegmentOption(value: PaletteEngine.Perspective.roles, label: L10n.tr("角色配色")),
                    WingSegmentOption(value: PaletteEngine.Perspective.tints, label: L10n.tr("色阶")),
                    WingSegmentOption(value: PaletteEngine.Perspective.harmony, label: L10n.tr("和谐"))
                ],
                selection: model.perspective,
                padX: PanelToken.Wing.segTabPadX
            ) {
                model.perspective = $0
            }
            Spacer(minLength: 0)
            // 色阶 / 和谐只依赖当前取色，明暗切换只在角色配色页有意义（用户口径）。
            if model.perspective == .roles {
                WingSegment(
                    options: [
                        WingSegmentOption(value: PaletteEngine.Mode.light, label: L10n.tr("明")),
                        WingSegmentOption(value: PaletteEngine.Mode.dark, label: L10n.tr("暗"))
                    ],
                    selection: model.mode,
                    padX: PanelToken.Wing.segTabPadX
                ) {
                    model.mode = $0
                }
                .accessibilityLabel(L10n.tr("明 / 暗"))
            }
            closeButton
        }
    }

    private var closeButton: some View {
        Button {
            model.closeWing(refocus: true)
        } label: {
            Image(systemName: "xmark")
                .font(PanelToken.Typography.iconSmall)
                .foregroundStyle(closeHovering ? PanelToken.textPrimary : PanelToken.textSecondary)
                .frame(width: PanelToken.Wing.close, height: PanelToken.Wing.close)
                .background(
                    closeHovering ? PanelToken.buttonHover : Color.clear,
                    in: RoundedRectangle(cornerRadius: PanelToken.Radius.pickButton)
                )
                .contentShape(RoundedRectangle(cornerRadius: PanelToken.Radius.pickButton))
        }
        .buttonStyle(.plain)
        .onHover { closeHovering = $0 }
        .accessibilityLabel(L10n.tr("关闭面板"))
    }

    // MARK: - ② 源行：来源分段 + 取色 chip + 还原 / 风格下拉（S3）

    private var sourceRow: some View {
        HStack(spacing: PanelToken.Space.scale6) {
            WingSegment(
                options: [
                    WingSegmentOption(value: PaletteEngine.Source.derive, label: L10n.tr("从当前取色衍生")),
                    WingSegmentOption(value: PaletteEngine.Source.preset, label: L10n.tr("通用预设"))
                ],
                selection: model.source,
                padX: PanelToken.Wing.segSourcePadX
            ) {
                model.changeSource($0)
            }
            if model.source == .derive {
                // 内联取色 chip：色块 + #HEX（原型 span 12×12、mono 11/600）。
                HStack(spacing: PanelToken.Space.scale4) {
                    RoundedRectangle(cornerRadius: PanelToken.Radius.anchor)
                        .fill(Color(model.pick))
                        .frame(width: PanelToken.Wing.anchor, height: PanelToken.Wing.anchor)
                        .overlay(
                            RoundedRectangle(cornerRadius: PanelToken.Radius.anchor)
                                .strokeBorder(PanelToken.hairline, lineWidth: 1)
                        )
                    Text(model.pickHex)
                        .font(PanelToken.Typography.chipHex)
                        .foregroundStyle(PanelToken.textPrimary)
                }
            }
            Spacer(minLength: 0)
            if model.anyModified {
                restoreAllButton
            }
            if model.source == .preset {
                StyleDropdownTrigger(model: model)
            }
        }
    }

    /// S3 还原全部：有填入时显示（S7 接入 model.restoreAll）。
    private var restoreAllButton: some View {
        Button {
            model.restoreAll()
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(PanelToken.Typography.iconSmall)
                .foregroundStyle(PanelToken.textSecondary)
                .frame(
                    width: PanelToken.Component.attachedPanel.closeButton,
                    height: PanelToken.Component.attachedPanel.closeButton
                )
                .contentShape(RoundedRectangle(cornerRadius: PanelToken.Radius.titleRowButton))
        }
        .buttonStyle(.plain)
        .help(L10n.tr("还原全部"))
        .accessibilityLabel(L10n.tr("还原全部"))
    }

    // MARK: - ③ 色板区

    private var swatchArea: some View {
        VStack(spacing: PanelToken.Wing.cellGap) {
            ForEach(Array(PaletteEngine.roleRows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: PanelToken.Wing.cellGap) {
                    ForEach(row, id: \.self) { key in
                        roleCell(key)
                    }
                }
            }
        }
    }

    /// 色阶 / 和谐：色块行高按剩余高度均分（撑满面板，不留大块空白）。
    @ViewBuilder
    private var referenceArea: some View {
        switch model.perspective {
        case .roles:
            EmptyView()
        case .tints:
            tintsArea
        case .harmony:
            harmonyArea
        }
    }

    private var tintsArea: some View {
        let entries = PaletteEngine.tints(model.pick)
        if PanelModel.isHeightCapped(model.renderAux) {
            // 封顶滚动时没有确定高度，用固定行高（不再按剩余高度均分）。
            return AnyView(tintsRows(entries, rowHeight: PanelToken.Wing.ladder))
        }
        return AnyView(GeometryReader { geo in
            let count = CGFloat(entries.count)
            let gaps = CGFloat(max(entries.count - 1, 0)) * PanelToken.Wing.ladderGap
            let rowHeight = max(
                PanelToken.Wing.ladder,
                (geo.size.height - gaps) / max(count, 1)
            )
            tintsRows(entries, rowHeight: rowHeight)
        })
    }

    private func tintsRows(
        _ entries: [(label: String, color: ColorFormat.RGB)], rowHeight: CGFloat
    ) -> some View {
        VStack(spacing: PanelToken.Wing.ladderGap) {
            ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                SwatchCell(
                    model: model,
                    key: "t\(index)",
                    hexText: ColorFormat.hexString(entry.color),
                    color: entry.color,
                    label: L10n.tr(entry.label),
                    height: rowHeight,
                    inlineLabel: true,
                    warn: nil,
                    // S4：色阶 / 和谐是只读参考色，不写入角色配色 → 无「写入」按钮。
                    writable: false
                )
            }
        }
    }

    /// 和谐：4 类色轮关系分组（近似色 / 互补色 / 分裂互补色 / 三色），每组一行
    /// 组名 + 色块（2 / 3 格，3 列栅格对齐）。
    private var harmonyArea: some View {
        let groups = PaletteEngine.harmony(model.pick)
        if PanelModel.isHeightCapped(model.renderAux) {
            return AnyView(harmonyGroups(
                groups,
                width: PanelToken.Wing.width - PanelToken.Wing.pad * 2,
                swatchHeight: PanelToken.Wing.harmony
            ))
        }
        return AnyView(GeometryReader { geo in
            let blockHeight = (geo.size.height - PanelToken.Wing.cellGap * 3) / 4
            let swatchHeight = max(
                PanelToken.Wing.harmony,
                blockHeight - PanelToken.Wing.harmonyTitle - PanelToken.Wing.harmonyTitleGap
                    - PanelToken.Wing.roleName
            )
            harmonyGroups(groups, width: geo.size.width, swatchHeight: swatchHeight)
        })
    }

    private func harmonyGroups(
        _ groups: [PaletteEngine.HarmonyGroup], width: CGFloat, swatchHeight: CGFloat
    ) -> some View {
        let gap = PanelToken.Wing.cellGap
        let cellWidth = (width - 2 * gap) / 3
        return VStack(alignment: .leading, spacing: gap) {
            ForEach(Array(groups.enumerated()), id: \.offset) { groupIndex, group in
                VStack(alignment: .leading, spacing: PanelToken.Wing.harmonyTitleGap) {
                    Text(L10n.tr(group.title))
                        .font(PanelToken.Typography.wingSection)
                        .foregroundStyle(PanelToken.textPrimary)
                        .frame(height: PanelToken.Wing.harmonyTitle, alignment: .leading)
                    HStack(spacing: gap) {
                        ForEach(Array(group.items.enumerated()), id: \.offset) { index, item in
                            SwatchCell(
                                model: model,
                                key: "h\(groupIndex)-\(index)",
                                hexText: ColorFormat.hexString(item.color),
                                color: item.color,
                                label: L10n.tr(item.label),
                                height: swatchHeight,
                                inlineLabel: false,
                                warn: nil,
                                writable: false
                            )
                            .frame(width: cellWidth)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    /// S3 说明行（原型 `.cz-refnote`）：色阶 / 和谐页显示，不占角色配色页。
    private var refNote: some View {
        Text(L10n.trf("基于当前取色 %@ 的参考色，不影响角色配色", model.pickHex))
            .font(PanelToken.Typography.refNote)
            .foregroundStyle(PanelToken.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: PanelToken.Size.palette.refNote, alignment: .leading)
    }

    private func roleCell(_ key: PaletteEngine.RoleKey) -> some View {
        let scheme = model.currentScheme
        return SwatchCell(
            model: model,
            key: key.rawValue,
            hexText: ColorFormat.hexString(scheme[key]),
            color: scheme[key],
            label: L10n.role(PaletteEngine.roleMeta[key]!.name),
            height: PanelToken.Wing.swatch,
            inlineLabel: false,
            warn: key == .primary ? PaletteEngine.primaryWarn(scheme) : nil,
            // role 必须传：填入按钮 / 已修改点标 / 右键菜单全靠它（漏传过 → S7 入口全不出现）。
            role: key,
            ariaName: model.roleName(key)
        )
    }

    // MARK: - ⑥ 导出

    private var exportRow: some View {
        HStack(spacing: PanelToken.Space.scale8) {
            ExportButton(
                model: model,
                key: "x-css",
                primary: true,
                title: L10n.tr("复制 CSS 变量"),
                text: model.cssText()
            )
            ExportButton(
                model: model,
                key: "x-md",
                title: L10n.tr("复制角色清单"),
                text: model.mdText()
            )
        }
    }

    // MARK: - 写入菜单（根层定位，覆盖各段）

    // MARK: - Toast（S7：填入 / 还原 / 撤销）

    @ViewBuilder
    private var toastLayer: some View {
        Group {
            switch model.toast {
            case .none:
                EmptyView()
            case .filled(let role):
                toastShell {
                    HStack(spacing: PanelToken.Space.scale6) {
                        Text(L10n.trf("已填入%@", role))
                        if model.hasFillUndo { fillUndoButton }
                    }
                }
            case .restored(let role):
                toastShell {
                    HStack(spacing: PanelToken.Space.scale6) {
                        Text(L10n.trf("已还原%@", role))
                        if model.hasFillUndo { fillUndoButton }
                    }
                }
            case .restoredAll:
                toastShell {
                    Text(L10n.tr("已还原全部"))
                }
            case .undone:
                // 审计 07：撤销后栈里还有更早的步骤 → 仍给「撤销」按钮，可逐级回退。
                toastShell {
                    HStack(spacing: PanelToken.Space.scale6) {
                        Text(L10n.tr("已回退一步"))
                        if model.hasFillUndo { fillUndoButton }
                    }
                }
            }
        }
        .transition(ToastTransition())
        .animation(.easeOut(duration: 0.16), value: model.toast)
    }

    /// toast 内的「撤销」（原型 .cr-toast button：hover 白 12%）。
    private var fillUndoButton: some View {
        Button {
            model.undoFill()
        } label: {
            HStack(spacing: PanelToken.Space.scale4) {
                Image(systemName: "arrow.uturn.backward")
                    .font(PanelToken.Typography.iconBadge)
                Text(L10n.tr("撤销"))
            }
            .font(PanelToken.Component.undoToast.textStyle)
            .foregroundStyle(PanelToken.Component.undoToast.undoForeground)
            .frame(height: PanelToken.Component.undoToast.undoButtonHeight)
            .padding(.horizontal, PanelToken.Space.scale8)
            .background {
                if fillUndoHovering {
                    Capsule().fill(PanelToken.Component.undoToast.undoHoverBackground)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { fillUndoHovering = $0 }
        .accessibilityLabel(L10n.tr("撤销"))
    }

    @State private var fillUndoHovering = false

    private func toastShell<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: PanelToken.Space.scale6) { content() }
            .font(PanelToken.Component.undoToast.textStyle)
            .foregroundStyle(PanelToken.Component.undoToast.foreground)
            .padding(.leading, PanelToken.Space.scale12)
            .padding(.trailing, PanelToken.Space.scale6)
            .frame(height: PanelToken.Component.undoToast.height)
            .background(Capsule().fill(PanelToken.Component.undoToast.background))
            .tokenShadow(PanelToken.Shadow.toast)
            .fixedSize()
    }
}

