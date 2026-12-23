import AppKit
import SwiftUI

/// 设置菜单与主菜单本地化（task-23）：
/// - 顶栏「设置」菜单：外观（跟随系统 / 亮色 / 暗色）+ 语言（中文 / English），
///   同一套构建函数同时供菜单栏与顶栏右键菜单复用；
/// - 主菜单（文件 / 编辑 / 窗口 / 帮助…）按产品语言整体切换，不跟系统语言；
/// - 语言切换后 bump `PanelModel.language` 驱动视图重渲染（SwiftUI 不观察静态值）。
@MainActor
final class MenuController: NSObject {
    static let shared = MenuController()
    static let settingsID = NSUserInterfaceItemIdentifier("cv-settings-menu")
    static let openSettingsID = NSUserInterfaceItemIdentifier("cv-open-settings")
    static let languageDidChange = Notification.Name("cv-language-did-change")

    private weak var model: PanelModel?
    private var installed = false
    /// didUpdate 自愈去重（每次 runloop 至多查一次）。
    private var repairPending = false

    func install(model: PanelModel) {
        self.model = model
        guard !installed else { return }
        installed = true
        apply()
        // SwiftUI 建菜单时机晚于 onAppear（实测 2.5s dump 时才就绪）：
        // 激活 / 任意窗口成为 key 时重入，另加三档延迟兜底（均幂等）。
        NotificationCenter.default.addObserver(
            self, selector: #selector(relocalize),
            name: NSApplication.didBecomeActiveNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(relocalize),
            name: NSWindow.didBecomeKeyNotification, object: nil
        )
        for delay in [0.3, 1.0, 2.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.apply()
            }
        }
        // 观察者不 remove：MenuController 是进程级单例，与主窗同生命周期。
        // SwiftUI 会在外观切换 / 场景重算时重建主菜单，冲掉「设置」与翻译
        // （task-23 真机反馈：设置项操作后消失、File/Edit 回英文）——
        // 每帧 didUpdate 后哨兵检查，真被冲掉才重装（幂等、廉价）。
        NotificationCenter.default.addObserver(
            self, selector: #selector(scheduleRepair),
            name: NSApplication.didUpdateNotification, object: nil
        )
        // ⌘, 本地事件兜底（审计 11）：SwiftUI 重建主菜单会短暂冲掉「设置…」菜单项，
        // 菜单 key equivalent 那一刻接不住；本地 monitor 稳定触发（任何窗口 key 都生效）。
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let isComma = event.charactersIgnoringModifiers == "," || event.keyCode == 43
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard isComma, mods == .command else { return event }
            ColorValueApp.openSettingsWindow()
            return nil
        }
    }

    @objc private func scheduleRepair() {
        guard !repairPending else { return }
        repairPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.repairPending = false
            if self.needsRepair() { self.apply() }
        }
    }


    /// 哨兵：「设置」/「设置…」被 SwiftUI 重建冲掉，或 File 菜单标题退回非产品语言。
    private func needsRepair() -> Bool {
        guard let main = NSApp.mainMenu else { return false }
        if !main.items.contains(where: { $0.identifier == Self.settingsID }) { return true }
        let appItems = main.items.first?.submenu?.items ?? []
        if !appItems.contains(where: { $0.identifier == Self.openSettingsID }) { return true }
        let expected = L10n.translateMenu("File")
        if let file = main.items.first(where: { $0.title == "File" || $0.title == "文件" }),
           file.title != expected {
            return true
        }
        return false
    }

    // MARK: - 设置菜单（菜单栏 + 右键共用）

    /// 每次现建：radio 状态永远反映当前设置；右键菜单直接挂子菜单级联展开。
    func makeSettingsMenu() -> NSMenu {
        let settings = NSMenu(title: L10n.tr("设置"))

        let appearance = NSMenu(title: L10n.tr("外观"))
        let currentAppearance = UserDefaults.standard.string(forKey: "appearance") ?? "system"
        for (value, title) in [
            ("system", L10n.tr("跟随系统")),
            ("light", L10n.tr("亮色")),
            ("dark", L10n.tr("暗色"))
        ] {
            let item = NSMenuItem(title: title, action: #selector(setAppearance(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = value
            item.state = value == currentAppearance ? .on : .off
            appearance.addItem(item)
        }
        let appearanceItem = NSMenuItem(title: L10n.tr("外观"), action: nil, keyEquivalent: "")
        appearanceItem.submenu = appearance
        settings.addItem(appearanceItem)

        // 语言项按各自语言原名显示，不随 tr 翻译。
        let language = NSMenu(title: L10n.tr("语言"))
        for (value, title) in [("zh", "中文"), ("en", "English")] {
            let item = NSMenuItem(title: title, action: #selector(setLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = value
            item.state = value == L10n.lang ? .on : .off
            language.addItem(item)
        }
        let languageItem = NSMenuItem(title: L10n.tr("语言"), action: nil, keyEquivalent: "")
        languageItem.submenu = language
        settings.addItem(languageItem)

        // 色值格式（真机反馈：菜单栏与顶栏右键的「设置」也要有色值项）：
        // 8 个可勾选项，与设置窗口同源同锁（至少 1 项 / 最多 5 项）。
        if let model {
            let formats = NSMenu(title: L10n.tr("色值格式"))
            let enabled = model.enabledFormats
            for key in PanelToken.Defaults.formatOrder {
                let on = enabled.contains(key)
                let item = NSMenuItem(
                    title: ColorFormat.formatName(key),
                    action: #selector(toggleFormat(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = key
                item.state = on ? .on : .off
                item.isEnabled = !model.formatLocked(key)
                formats.addItem(item)
            }
            let formatsItem = NSMenuItem(
                title: L10n.tr("色值格式"), action: nil, keyEquivalent: ""
            )
            formatsItem.submenu = formats
            settings.addItem(formatsItem)
        }

        return settings
    }

    /// 菜单里切换色值格式（与设置窗口共用 PanelModel.setFormat）。
    @objc private func toggleFormat(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String, let model else { return }
        model.setFormat(key, enabled: !model.enabledFormats.contains(key))
        apply() // 重刷菜单勾选态（主菜单里的设置子菜单是常驻的）
    }

    @objc private func setAppearance(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        applyAppearance(value)
    }

    /// 外观切换（菜单与设置窗口共用）。
    func applyAppearance(_ value: String) {
        UserDefaults.standard.set(value, forKey: "appearance")
        ColorValueApp.applyAppearance(value)
    }

    @objc private func setLanguage(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        applyLanguage(value)
    }

    /// 语言切换（菜单与设置窗口共用；不做「值未变就跳过」，见下）。
    func applyLanguage(_ value: String) {
        // 不做「值未变就跳过」：点当前语言也应立即修复可能被 SwiftUI 冲掉的菜单
        // （task-23 真机反馈：已是中文再点中文，File 等仍是英文且不自愈）。
        UserDefaults.standard.set(value, forKey: "language")
        L10n.lang = value
        model?.language = value // @Published 变化 → 主面板与展开翼全部重渲染
        apply() // 主菜单 + 设置菜单 + 标题一并切语言
        NotificationCenter.default.post(name: Self.languageDidChange, object: nil)
        // SwiftUI 的重建可能落在本事件之后：延迟再申两次，压掉英文闪现（幂等）。
        for delay in [0.3, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.apply()
            }
        }
    }

    // MARK: - 主菜单本地化

    @objc private func relocalize() {
        apply()
    }

    /// 本地化主菜单 + 插入/刷新「设置」菜单（幂等，可重复调）。
    private func apply() {
        localizeMainMenus()
        insertSettingsMenu()
        insertOpenSettingsItem()
        // 标题 = 产品名（中文「取色」/ 英文 ColorValue），随语言切换；
        // 应用菜单名同理——translateMenu 会把「取色」误翻成 Pick，这里显式钉住。
        let title = L10n.lang == "en" ? "ColorValue" : "拾色"
        for window in NSApp.windows where window.styleMask.contains(.titled) {
            if window.identifier == ColorValueApp.settingsWindowID {
                window.title = L10n.tr("设置")
            } else if window.identifier?.rawValue == LaunchDestination.studio.rawValue {
                window.title = title + " Studio"
            } else if window === ColorValueApp.mainWindow() {
                window.title = title
            }
        }
        NSApp.mainMenu?.items.first?.title = title
    }

    private func insertSettingsMenu() {
        guard let main = NSApp.mainMenu else { return }
        // 幂等：同标识先摘再插。
        if let existing = main.items.first(where: { $0.identifier == Self.settingsID }) {
            main.removeItem(existing)
        }
        let item = NSMenuItem(title: L10n.tr("设置"), action: nil, keyEquivalent: "")
        item.identifier = Self.settingsID
        item.submenu = makeSettingsMenu()
        // 放在应用菜单之后（索引 1），符合 macOS 设置项惯例。
        main.insertItem(item, at: min(1, main.items.count))
    }

    /// 应用菜单里的「设置…」（⌘,）：审计 11 —— SwiftUI `commands` 属性从未挂进 Scene，
    /// 直接走 AppKit 主菜单项（与齿轮同一 `openSettingsWindow`，任意窗口 key 时都生效）。
    private func insertOpenSettingsItem() {
        guard let appMenu = NSApp.mainMenu?.items.first?.submenu else { return }
        if let existing = appMenu.items.first(where: { $0.identifier == Self.openSettingsID }) {
            existing.title = L10n.tr("设置…")
            return
        }
        let item = NSMenuItem(
            title: L10n.tr("设置…"), action: #selector(openSettings), keyEquivalent: ","
        )
        item.keyEquivalentModifierMask = [.command]
        item.target = self
        item.identifier = Self.openSettingsID
        let separator = appMenu.items.firstIndex(where: { $0.isSeparatorItem })
        appMenu.insertItem(item, at: separator.map { $0 + 1 } ?? 1)
    }

    @objc private func openSettings() {
        ColorValueApp.openSettingsWindow()
    }

    private func localizeMainMenus() {
        guard let main = NSApp.mainMenu else { return }
        for item in main.items {
            if item.identifier == Self.settingsID {
                item.title = L10n.tr("设置")
                item.submenu = makeSettingsMenu()
                continue
            }
            if let submenu = item.submenu {
                localize(submenu)
            }
            item.title = L10n.translateMenu(item.title)
        }
    }

    private func localize(_ menu: NSMenu) {
        for item in menu.items {
            if let submenu = item.submenu {
                localize(submenu)
            }
            item.title = L10n.translateMenu(item.title)
        }
    }
}
