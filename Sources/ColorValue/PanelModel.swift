import AppKit
import Foundation

/// S7 填入 / 还原提示（§5 Toast）。
enum WingToast: Equatable {
    case none
    case filled(String)      // 「已填入{角色}」6s（栈非空时附「撤销」按钮）
    case restored(String)    // 「已还原{角色}」6s（同上）
    case restoredAll         // 「已还原全部」1.4s
    case undone              // 「已撤销」（栈仍非空时续 6s 以便逐级回退，栈空 1.4s）
}

/// S7 逐级撤销栈条目：动作前该明暗的整张覆盖表（原型 undoStack push 语义）。
struct FillUndoEntry: Equatable {
    let mode: PaletteEngine.Mode
    let prev: [String: ColorFormat.RGB]
    /// 衍生锚点快照（S7 扩展：衍生来源的「填入」= 换锚点）。
    let anchor: PaletteEngine.RoleKey
}

/// 主面板 + 配色参考展开翼的共享状态（交接稿 §6.1 状态表）。
/// 槽位、输入草稿、悬停色与展开翼的来源 / 风格 / 明暗 / 视角、写入撤销、
/// 复制与提示都收在这里，供主窗口与展开翼窗口同时观察。
@MainActor
final class PanelModel: ObservableObject {

    // MARK: - 主面板槽位（v1）

    @Published var pick: ColorFormat.RGB = PanelToken.defaultPick
    @Published var front: ColorFormat.RGB = PanelToken.defaultFront
    @Published var back: ColorFormat.RGB = PanelToken.defaultBack
    @Published var frontDraft: String?
    @Published var backDraft: String?
    /// 悬停色：调色器常用色与展开翼色块共用，实时预览优先显示它。
    @Published var hoverColor: ColorFormat.RGB?
    /// 主面板大号 HEX 编辑中：翼的 Esc 监听据此让路，不关翼。
    @Published var hexEditing = false
    /// 系统取样进行中：此期间 Esc / 点击外部的收起监听让路。
    @Published var sampling = false
    /// 键盘导航模式（审计 D2）：只有按过 Tab 才让「⋯」靠焦点显形——
    /// 否则 macOS 给新窗第一个可聚焦控件自动上焦，开面板就常驻亮一个按钮。
    @Published var keyboardNav = false

    // MARK: - 展开翼状态（v2 §6.1）

    /// 附着面板当前内容（§6.1 互斥：主窗口同时只有一个附着面板）。
    /// task-28 先落状态与互斥；交叉淡化 / 高度联动动画在 task-30（S5/S6）。
    enum Aux: String {
        case none, contrast, palette
    }

    @Published var aux: Aux = .none

    /// 附着面板是否打开（= aux 非空）。保留旧名：开合 sink / Esc / 失焦路径读取。
    var wingOpen: Bool { aux != .none }

    // MARK: - 高度状态（task-30，§3 / §4 / §6）

    /// 主面板目标内容高对应的 aux：打开时写入，收起时回 nil（驱动 ContentView 高度）。
    @Published var heightAux: Aux?
    /// 附着面板内容渲染对应的 aux：打开时随 heightAux 更新，收起后保留
    /// （淡出期面板背景与内容保持原高，不闪缩）。视图 frame 与页签切换读它。
    @Published var renderAux: Aux = .palette
    /// S3 默认来源 = 从当前取色衍生（`default.paletteSource`）。
    @Published var source: PaletteEngine.Source = .derive
    /// 衍生锚点（用户新需求）：从当前取色衍生时取色填入的角色，默认主色；
    /// 选任一角色后其余角色围绕它重新衍生（`PaletteEngine.deriveScheme(anchor:)`）。
    @Published var deriveAnchor: PaletteEngine.RoleKey = .primary
    @Published var style: PaletteEngine.Style = PaletteEngine.Style.all[0]
    @Published var mode: PaletteEngine.Mode = .light
    @Published var perspective: PaletteEngine.Perspective = .roles
    /// S3 源行风格下拉（预设时）：点外部 / Esc 关闭。
    @Published var styleOpen = false
    /// ⓘ WCAG 浮层开合（S2；随对比度面板卸载 / 切换时重置）。
    @Published var infoOpen = false
    /// S3 「还原全部」显隐：有角色被填入 / 锚点不是主色时 true（原型 anyModified）。
    var anyModified: Bool { !fills.isEmpty || deriveAnchor != .primary }

    // MARK: - 填入 / 还原 / 撤销（S7，原型 ovr / fillRole / restore / doUndo）

    /// 按明 / 暗分存的角色覆盖（原型 `ovr`）：key = `mode.rawValue/role.rawValue`。
    @Published var fills: [String: ColorFormat.RGB] = [:]
    /// 逐级撤销栈：每步记录动作前该明暗的整张覆盖表（S7 逐级撤销）。
    private var fillUndo: [FillUndoEntry] = []

    static func fillKey(_ mode: PaletteEngine.Mode, _ role: PaletteEngine.RoleKey) -> String {
        "\(mode.rawValue)/\(role.rawValue)"
    }

    /// 撤销栈非空（fill/restore 的 toast 才显「撤销」）。
    var hasFillUndo: Bool { !fillUndo.isEmpty }

    /// A locked role keeps its displayed RGB when the base changes. Each appearance
    /// has its own override and uses the same undo stack as a manual fill.
    func toggleLock(_ role: PaletteEngine.RoleKey) {
        let key = Self.fillKey(mode, role)
        pushFillUndo()
        let locked = fills[key] != nil
        let color = currentScheme[role]
        fills[key] = locked ? nil : color
    }

    /// 填入禁用：衍生来源里当前锚点已经等于取色（原型 fillDisabled 推广）。
    func fillDisabled(_ role: PaletteEngine.RoleKey) -> Bool {
        source == .derive && role == deriveAnchor && fills[Self.fillKey(mode, role)] == nil
    }

    func isModified(_ mode: PaletteEngine.Mode, _ role: PaletteEngine.RoleKey) -> Bool {
        fills[Self.fillKey(mode, role)] != nil
            || (source == .derive && deriveAnchor != .primary && role == deriveAnchor)
    }

    /// 填入：衍生来源 = 选该角色为取色锚点（其余角色围绕它重新衍生，跨明暗生效）；
    /// 预设来源 = 该明暗的单角色覆盖。压撤销栈；6s 带撤销 toast。
    func fill(_ role: PaletteEngine.RoleKey) {
        guard !fillDisabled(role) else { return }
        pushFillUndo()
        if source == .derive {
            fills[Self.fillKey(mode, role)] = nil
            deriveAnchor = role
        } else {
            fills[Self.fillKey(mode, role)] = pick
        }
        showToast(.filled(roleName(role)), milliseconds: UInt64(PanelToken.Motion.toastFilled))
    }

    /// 还原单角色：衍生来源 = 锚点回主色；预设 = 删该明暗覆盖。压撤销栈；6s toast。
    func restore(_ role: PaletteEngine.RoleKey) {
        guard isModified(mode, role) else { return }
        pushFillUndo()
        if fills[Self.fillKey(mode, role)] != nil {
            fills[Self.fillKey(mode, role)] = nil
        } else if source == .derive {
            deriveAnchor = .primary
        }
        showToast(.restored(roleName(role)), milliseconds: UInt64(PanelToken.Motion.toastFilled))
    }

    /// 还原全部：清空两明暗覆盖 + 锚点回主色 + 撤销栈；1.4s toast（栈已空，不显撤销）。
    func restoreAll() {
        fills.removeAll()
        fillUndo.removeAll()
        deriveAnchor = .primary
        showToast(.restoredAll, milliseconds: UInt64(PanelToken.Motion.toastRestoreAll))
    }

    /// 逐级撤销：回退栈顶整张覆盖表与锚点（原型 doUndo）。
    /// 栈仍非空时提示条续 6s 并继续带「撤销」按钮，当前界面可连续回退（审计 07）。
    func undoFill() {
        guard let entry = fillUndo.popLast() else { return }
        fills = entry.prev
        deriveAnchor = entry.anchor
        showToast(
            .undone,
            milliseconds: UInt64(
                hasFillUndo ? PanelToken.Motion.toastFilled : PanelToken.Motion.toastShort
            )
        )
    }

    /// 切源 / 切风格时清空填入 + 锚点 + 撤销栈 + toast（原型 clearAllOverrides）。
    private func clearAllFills() {
        fills.removeAll()
        fillUndo.removeAll()
        deriveAnchor = .primary
        toastTask?.cancel()
        toast = .none
    }

    private func pushFillUndo() {
        fillUndo.append(FillUndoEntry(mode: mode, prev: fills, anchor: deriveAnchor))
    }

    /// toast / 填入提示 / 无障碍名：zh = copy-zh-en role.* 的 `{角色}`（表面、次要按钮底色
    /// 用表值），en =表 role.* 译文（Background / Surface / ...）；色块可见标签仍走
    /// `L10n.role()`（en = "Bg"，原型 ROLE_META.name、L10nTests 钉，见 task-33 过程记录）。
    func roleName(_ role: PaletteEngine.RoleKey) -> String {
        let zhKey: String
        switch role {
        case .surface: zhKey = "卡片表面"
        case .secondary: zhKey = "次要按钮底色"
        default: zhKey = PaletteEngine.roleMeta[role]?.name ?? ""
        }
        return L10n.tr(zhKey)
    }

    @Published var toast: WingToast = .none
    /// 复制成功键（色块 `w-…`、导出 `x-css` / `x-md`），1400ms 后复原。
    @Published var copiedKey: String?
    /// × / Esc 收起后让焦点回入口按钮的信号（ColorEditorView 监听）。
    @Published var refocusTick = 0
    /// 最近一次 refocus 收起的是哪个入口（焦点要回到对应按钮，审计 09）。
    @Published var refocusTarget: Aux = .palette
    /// 界面语言 zh / en（task-23）：L10n.lang 是静态值 SwiftUI 观察不到，
    /// 切语言时 bump 这个字段，所有观察 model 的视图即重渲染取新文案。
    @Published var language: String = L10n.lang

    private var copyTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    // MARK: - 槽位读写

    func slot(_ mode: EditorMode) -> ColorFormat.RGB {
        switch mode {
        case .pick: pick
        case .front: front
        case .back: back
        }
    }

    /// 调色器 / 系统取色 / 填入写入：同时清掉该槽位的输入草稿（v1 语义）。
    func setSlot(_ mode: EditorMode, _ color: ColorFormat.RGB) {
        switch mode {
        case .pick: pick = color
        case .front:
            front = color
            frontDraft = nil
        case .back:
            back = color
            backDraft = nil
        }
    }

    /// HEX 输入逐字提交：只写颜色、不清草稿。
    func commitSlot(_ mode: EditorMode, _ color: ColorFormat.RGB) {
        switch mode {
        case .pick: pick = color
        case .front: front = color
        case .back:
            back = color
        }
    }

    // MARK: - 展开翼开合（§4.2）

    func toggleWing() {
        toggleAux(.palette)
    }

    /// §6.1 互斥：入口 A ↔ B 原位切换（不先收再开）；再点当前入口收起。
    func toggleAux(_ target: Aux) {
        guard target != .none else { return }
        if aux == target {
            closeWing(refocus: false)
        } else {
            // 对比度面板卸载时其浮层状态不保留（原型组件卸载即重置）。
            infoOpen = false
            aux = target
        }
    }

    /// 来源切换（原型 changeSource）：变更才清 toast（S7 接填入后一并清空填入），
    /// 任何情况都关风格下拉。
    func changeSource(_ source: PaletteEngine.Source) {
        if self.source != source {
            self.source = source
            clearAllFills()
        }
        styleOpen = false
    }

    /// 风格切换（原型 changeStyle）：同上。Style 非 Equatable，按 id 判同。
    func changeStyle(_ style: PaletteEngine.Style) {
        if self.style.id != style.id {
            self.style = style
            clearAllFills()
        }
        styleOpen = false
    }

    /// 收起：关菜单、清悬停色；refocus 时给入口回焦信号（× 与 Esc 走这条）。
    func closeWing(refocus: Bool) {
        guard aux != .none else { return }
        let closingAux = aux
        aux = .none
        styleOpen = false
        infoOpen = false
        hoverColor = nil
        if refocus {
            refocusTarget = closingAux
            refocusTick += 1
        }
    }

    // MARK: - 当前色板（§6.1：展开翼内不存颜色，每次当场计算）

    func scheme(_ mode: PaletteEngine.Mode) -> PaletteEngine.Scheme {
        var result: PaletteEngine.Scheme
        switch source {
        case .preset: result = PaletteEngine.presetScheme(style, mode)
        case .derive: result = PaletteEngine.deriveScheme(pick, mode, anchor: deriveAnchor)
        }
        // S7：覆盖后 base + fills（示例 / 自检 / 导出同步）。
        for role in PaletteEngine.RoleKey.allCases {
            if let color = fills[Self.fillKey(mode, role)] {
                result[role] = color
            }
        }
        return result
    }

    var currentScheme: PaletteEngine.Scheme { scheme(mode) }

    /// S8：勾选格式有序列表（`enabledFormatsStorageKey` @AppStorage，
    /// 未知值过滤、空回退 `default.enabledFormats`；@AppStorage 主线程读写）。
    nonisolated(unsafe) static var enabledFormatsStorage: String =
        UserDefaults.standard.string(forKey: PanelToken.Defaults.formatsStorageKey) ?? ""

    /// 当前勾选格式（有序）：解析持久化值 → 只留合法 key、保序去重；
    /// 空或无合法项回退 `default.enabledFormats`（§8：至少保留 1 项）。
    var enabledFormats: [String] {
        Self.resolvedEnabledFormats(from: Self.enabledFormatsStorage)
    }

    /// S8 勾选：至少保留 1 项（`minEnabled` = 1，末项置灰）。
    func setFormat(_ key: String, enabled: Bool) {
        var order = enabledFormats
        if enabled {
            guard !order.contains(key), !formatLocked(key) else { return }
            order.append(key)
        } else {
            guard !formatLocked(key), let index = order.firstIndex(of: key) else { return }
            order.remove(at: index)
        }
        writeFormats(order)
    }

    private func writeFormats(_ order: [String]) {
        Self.enabledFormatsStorage = order.joined(separator: ",")
        UserDefaults.standard.set(Self.enabledFormatsStorage, forKey: PanelToken.Defaults.formatsStorageKey)
        // enabledFormats 是读静态串的计算属性，没有 @Published 变化——不发信号视图不刷新（勾选像「点不动」）。
        objectWillChange.send()
    }
    /// 一级页签 = `model.perspective`（`default.paletteTab` = roles）；
    /// S4 起预设来源也能看色阶 / 和谐，不再限制 effectivePerspective。

    var pickHex: String { ColorFormat.hexString(pick) }

    // MARK: - 高度公式（§3：目标 H = max(主面板内容高, 当前面板自然高)，封顶屏幕可视高）

    /// 主面板内容高：**固定 = 5 行高（`heightFiveRows` 605）**，不随勾选格式数 / 附着面板变化
    /// （用户口径：高度锁死，省掉开面板时的高度联动与随之而来的抖动/错位）。
    /// 605 同时 ≥ 配色参考自然高 586，两窗顶底对齐后附着面板也用同一高度。
    static var baseContentHeight: CGFloat {
        PanelToken.Size.mainPanel.heightFiveRows
    }

    /// 解析持久化串 → 合法有序列表（未知值过滤、空回退 `default.enabledFormats`，
    /// §8 至少保留 1 项）；实例属性与静态高度公式共用此规则。
    static func resolvedEnabledFormats(from raw: String) -> [String] {
        // 排序无意义（真机反馈）：勾选只决定显示集合，行序恒按 formatOrder 固定。
        let chosen = Set(raw.split(separator: ",").map(String.init))
        let order = PanelToken.Defaults.formatOrder.filter { chosen.contains($0) }
        guard !order.isEmpty else { return PanelToken.Defaults.enabledFormats }
        // 旧版本可存到 8 项：读路径也封顶，否则 5 项上限被绕过、605 固定高会被撑破。
        return Array(order.prefix(PanelToken.Size.mainPanel.maxFormatCount))
    }

    /// 格式勾选锁定（至少 1 项 / 最多 5 项）——设置窗与菜单共用这一处规则。
    func formatLocked(_ key: String) -> Bool {
        let enabled = enabledFormats
        return enabled.contains(key)
            ? enabled.count <= 1
            : enabled.count >= PanelToken.Size.mainPanel.maxFormatCount
    }

    /// 附着面板自然高：对比度 460，配色参考 586。
    static func attachedNatural(_ aux: Aux) -> CGFloat {
        switch aux {
        case .contrast: PanelToken.Size.attachedPanel.contrastMinHeight
        case .palette: PanelToken.Size.attachedPanel.paletteHeight
        case .none: 0
        }
    }

    /// 自然内容高（未封顶）：主面板基础高与当前面板自然高取大。
    static func naturalContentHeight(aux: Aux?) -> CGFloat {
        guard let aux else { return baseContentHeight }
        return max(baseContentHeight, attachedNatural(aux))
    }

    /// 目标内容高 H = min(自然高, max(下限, 屏幕可视高))。
    /// 审计 10：原先下限恒为 605，小可视区时封顶 / 滚动分支永不可达、窗口直接溢出屏幕；
    /// 现在可见高 < 605 时真的封顶到可见高（不低于 `minContentHeight`），由视图侧滚动兜住。
    static func targetContentHeight(aux: Aux?, visibleHeight: CGFloat? = nil) -> CGFloat {
        let natural = naturalContentHeight(aux: aux)
        let limit = visibleHeight ?? NSScreen.main?.visibleFrame.height ?? natural
        return min(natural, max(PanelToken.Size.mainPanel.minContentHeight, limit))
    }

    /// 封顶判定：目标 H 被屏幕截断 → 需要滚动（§6）。
    static func isHeightCapped(_ aux: Aux?, visibleHeight: CGFloat? = nil) -> Bool {
        naturalContentHeight(aux: aux) > targetContentHeight(aux: aux, visibleHeight: visibleHeight)
    }

    var sourceName: String {
        PaletteEngine.sourceName(source, style: style, base: pick)
    }

    // MARK: - Toast（S7：填入 / 还原 / 撤销）

    private func showToast(_ next: WingToast, milliseconds: UInt64) {
        toast = next
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: milliseconds * 1_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = .none
        }
    }

    // MARK: - 复制（§6.2：失败无反馈、界面不抖动）

    func copy(_ key: String, _ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else { return }
        copiedKey = key
        copyTask?.cancel()
        copyTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            self?.copiedKey = nil
        }
    }

    // MARK: - 导出（§8）

    func cssText() -> String {
        PaletteEngine.cssVariables(
            sourceName: sourceName,
            light: scheme(.light),
            dark: scheme(.dark)
        )
    }

    func mdText() -> String {
        PaletteEngine.markdownList(
            source: source, style: style, base: pick,
            scheme: currentScheme, mode: mode
        )
    }
}
