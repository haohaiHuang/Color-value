import AppKit
import SwiftUI

enum StudioGuide: String {
    case guide, video

    @MainActor func open() async -> Bool {
        let workspace = NSWorkspace.shared
        // Resolve the HTTPS handler without loading a remote page. HTML may be associated with an editor.
        let resource = L10n.lang == "en" ? rawValue + "-en" : rawValue
        guard let page = Bundle.main.url(forResource: resource, withExtension: "html"),
              let browser = workspace.urlForApplication(toOpen: URL(string: "https://example.invalid/")!)
        else { return false }
        do {
            _ = try await workspace.open([page], withApplicationAt: browser, configuration: .init())
            return true
        } catch { return false }
    }
}

enum LaunchDestination: String {
    case picker, studio
    static let key = "launchDestination"

    static func read(from defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .picker
    }

    @MainActor var window: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue == rawValue }
    }
}

@main
struct ColorValueApp: App {
    @StateObject private var studio = StudioSession()
    @AppStorage("language") private var language = "zh"
    // 启动时读取一次。设置中的切换只影响下次启动。
    private let start = LaunchDestination.read()
    private static var openWindow: OpenWindowAction?
    private static let status = StatusToggle()
    private static var wing: WingPanel?

    init() {
        // 裸可执行文件（非 .app 包）启动时默认不被当成 UI 应用，需显式声明。
        NSApplication.shared.setActivationPolicy(.regular)
        // @AppStorage 首帧前先套用上次选择，避免闪一下系统默认。
        Self.applyAppearance(UserDefaults.standard.string(forKey: "appearance") ?? "system")
    }
    var body: some Scene {
        Window(L10n.translateMenu("拾色"), id: LaunchDestination.picker.rawValue) {
            ContentView(model: studio.model, onOpenSettings: Self.openSettingsWindow)
                .modifier(WindowSetup(studio: studio, destination: .picker))
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(start == .picker ? .presented : .suppressed)

        Window(language == "en" ? "ColorValue Studio" : "拾色 Studio", id: LaunchDestination.studio.rawValue) {
            StudioRoot(studio: studio, model: studio.model)
                .modifier(WindowSetup(studio: studio, destination: .studio))
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
        .restorationBehavior(.disabled)
        .defaultLaunchBehavior(start == .studio ? .presented : .suppressed)
        .commands {
            CommandGroup(after: .help) {
                Button(studioText("快速上手", "Quick Start")) {
                    Self.showStudio()
                    if studio.page == .contrast { studio.navigate(.palette) }
                    let page = studio.page == .image ? studio.photoBench : studio.workbench
                    page.callAsyncJavaScript("showWelcome()", arguments: [:], in: nil, in: .page)
                }
                Button(studioText("使用说明", "User Guide")) { showGuide(.guide) }
                Button(studioText("观看操作视频", "Watch Tutorial")) { showGuide(.video) }
            }
            CommandMenu(studioText("颜色", "Color")) {
                ForEach(Array(StudioPage.tabs.enumerated()), id: \.offset) { index, page in
                    Button(page.name) { studio.show(page) }
                        .disabled(studio.modalPages.contains(studio.page))
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
                Divider()
                Button(studioText("取色并固定", "Pick and Pin")) { studio.sample(pin: true) }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Button(studioText("连续取色 · Esc 结束", "Collect · Esc to finish")) { studio.sample(collect: true) }
                Button(studioText("显示全部色卡", "Show All Cards")) { studio.cards.revealAll() }
                Button(studioText("关闭全部色卡", "Close All Cards")) { studio.cards.closeAll() }
                Button(studioText("冻结屏幕", "Freeze Screen")) { studio.freeze() }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                Button(studioText("固定选中颜色", "Pin Selected Color")) {
                    studio.pinSelected()
                }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                Divider()
                Button(studioText("拾色", "ColorValue")) { Self.showPicker() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
            }
        }
    }

    private func showGuide(_ page: StudioGuide) {
        Task {
            if !(await page.open()) {
                studio.issue = studioText("无法打开教程，请检查应用资源和默认浏览器。",
                                          "Couldn’t open the tutorial. Check the app resources and default browser.")
            }
        }
    }

    private struct WindowSetup: ViewModifier {
        let studio: StudioSession
        let destination: LaunchDestination
        @Environment(\.openWindow) private var open

        func body(content: Content) -> some View {
            content.onAppear {
                ColorValueApp.openWindow = open
                ColorValueApp.sharedModelInstance = studio.model
                if wing == nil { wing = WingPanel(model: studio.model) }
                status.install(model: studio.model, wing: wing)
                MenuController.shared.install(model: studio.model)
                if destination == .picker, let main = mainWindow() {
                    Topmost.shared.install(main)
                }
            }
        }
    }

    static func showStudio() { present(.studio) }
    static func showPicker() { present(.picker) }

    /// 隐藏来源窗口而不销毁 WebKit 和当前编辑。只允许拾色浮窗承载侧翼。
    private static func present(_ destination: LaunchDestination) {
        let source: LaunchDestination = destination == .studio ? .picker : .studio
        if destination == .studio {
            wing?.closeNow()
            NSApp.windows.first { $0.identifier == settingsWindowID }?.orderOut(nil)
        }
        source.window?.orderOut(nil)
        openWindow?(id: destination.rawValue)
        if let target = destination.window {
            if target.isMiniaturized { target.deminiaturize(nil) }
            target.makeKeyAndOrderFront(nil)
        }
        NSApp.activate()
    }

    /// task-32 S8：⌘, 与标题行 ⚙ 共用的设置窗口（复用已开的，避免多份）。
    static func openSettingsWindow() {
        if let existing = NSApp.windows.first(where: { $0.identifier == Self.settingsWindowID }) {
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let hosting = NSHostingController(rootView: SettingsView(model: sharedModel()))
        let window = NSWindow(contentViewController: hosting)
        window.title = L10n.tr("设置")
        window.identifier = Self.settingsWindowID
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.setContentSize(NSSize(
            width: PanelToken.Component.settingsWindow.width,
            height: PanelToken.Component.settingsWindow.height
        ))
        placeNearMain(window)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// 设置窗贴主面板右侧（放不下改左侧），顶边对齐；都放不下时夹回屏幕可视区。
    /// 真机反馈：默认弹出位置离主面板很远。
    private static func placeNearMain(_ window: NSWindow) {
        guard let main = mainWindow(), main.isVisible,
              let visible = (main.screen ?? NSScreen.main)?.visibleFrame else {
            window.center()
            return
        }
        let size = window.frame.size
        let gap = PanelToken.Component.attachedPanel.gapToMain
        var x = main.frame.maxX + gap
        if x + size.width > visible.maxX {
            x = main.frame.minX - gap - size.width
        }
        x = min(max(x, visible.minX), visible.maxX - size.width)
        var y = main.frame.maxY - size.height
        y = min(max(y, visible.minY), visible.maxY - size.height)
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }

    static let settingsWindowID = NSUserInterfaceItemIdentifier("cv-settings")

    static func mainWindow() -> NSWindow? { LaunchDestination.picker.window }

    /// 设置窗口共享 PanelModel（与主窗同实例，勾选实时反映到主面板）。
    private static func sharedModel() -> PanelModel {
        sharedModelInstance ?? PanelModel()
    }

    private static var sharedModelInstance: PanelModel?

    /// NSApp.appearance 覆盖本 app 全部窗口（主面板 + 展开翼），
    /// PanelToken 的动态色按生效外观解析，一处生效两窗同步。
    static func applyAppearance(_ value: String) {
        switch value {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }
}

// MARK: - 全屏置顶（task-18）

/// 主面板要在全屏空间里可见且压过全屏内容，三个条件缺一不可：
/// `canJoinAllSpaces`（所有空间可见）+ `fullScreenAuxiliary`（可进入全屏空间）+ `.floating` 层。
/// 实测坑：SwiftUI 给主窗标了 `fullScreenNone`，与 `fullScreenAuxiliary` 按位互斥
/// （AppKit 头文件：Primary/Auxiliary/None 至多取一），不先减掉就插不进去（task-17 失败根因）。
/// 另外 SwiftUI 可能在窗口事件后回写配置，所以空间切换 / 成为 key 时重申。
@MainActor
final class Topmost: NSObject {
    static let shared = Topmost()
    private static let cbKeyPath = "collectionBehavior"
    private var observing = false
    private var reassertPending = false
    /// KVO 重入闸：自己写回触发的嵌套通知直接忽略，否则 subtract 的空变更也会
    /// 再通知 → 无限递归爆栈（task-19 实测 SIGSEGV，崩溃栈在 observeValue→apply）。
    private var fixing = false

    func apply(_ window: NSWindow) {
        window.level = .floating
        var cb = window.collectionBehavior
        cb.subtract(.fullScreenNone)
        cb.insert([.canJoinAllSpaces, .fullScreenAuxiliary])
        // 单次整值赋值，只发一次通知（减 / 增各一次会多一轮嵌套）。
        window.collectionBehavior = cb
    }

    /// 套用并挂重申监听（幂等）。
    /// 实测（PROBE 时间序列）：SwiftUI 在 onAppear 后 ~100ms 回写默认配置
    /// （把 fullScreenNone 插回来、顶掉互斥的 auxiliary）；从顶栏弹出时也会再写一次，
    /// 导致窗口被熙出全屏空间、「弹出一会儿就消失」（task-19）。三道防线：
    /// 安装后延迟兑底重申；事件重申推到下一 runloop；KVO 保险丝同步纠正任何写回。
    func install(_ window: NSWindow) {
        apply(window)
        guard !observing else { return }
        observing = true
        // KVO 保险丝（实测 collectionBehavior 可 KVO）：谁改都逃不过，改完立即纠正。
        window.addObserver(self, forKeyPath: Self.cbKeyPath, options: [], context: nil)
        for at in [0.2, 0.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
                self?.applyIfMainWindow()
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(scheduleReassert),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(scheduleReassert),
            name: NSWindow.didBecomeKeyNotification, object: window
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(scheduleReassert),
            name: NSWindow.didResizeNotification, object: window
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(scheduleReassert),
            name: NSApplication.didBecomeActiveNotification, object: nil
        )
    }

    /// 保险丝回调：只在状态真坏时写，自己的写回再触发时状态已好 → 自终止，无循环。
    override func observeValue(
        forKeyPath keyPath: String?, of object: Any?,
        change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
    ) {
        guard keyPath == Self.cbKeyPath, let window = object as? NSWindow else {
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
            return
        }
        guard !fixing else { return }
        let cb = window.collectionBehavior
        guard cb.contains(.fullScreenNone) || !cb.contains(.fullScreenAuxiliary) else { return }
        fixing = true
        apply(window)
        fixing = false
    }

    @objc private func scheduleReassert() {
        guard !reassertPending else { return }
        reassertPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.reassertPending = false
            self.applyIfMainWindow()
        }
    }

    private func applyIfMainWindow() {
        guard let main = ColorValueApp.mainWindow() else { return }
        apply(main)
    }
}

// MARK: - 顶栏状态项（task-17：收起到顶部栏，全屏下也能弹出）

/// 菜单栏调色板图标：左键在「收起主面板 / 弹出主面板」间切换，右键弹菜单（取色 / 退出）。
/// 收起顺序（task-20 拍板，与最小化按钮一致）：**主窗体先 orderOut、再收展开翼**；
/// 翼的收起动画可能因主窗先隐而不跑完，由 WingPanel.syncWindow 的 0.31s 超时兑底兜住。
/// 弹出时激活 app 并前置。
@MainActor
private final class StatusToggle: NSObject {
    private var item: NSStatusItem?
    private weak var model: PanelModel?
    private weak var wing: WingPanel?

    func install(model: PanelModel, wing: WingPanel?) {
        guard item == nil else { return }
        self.model = model
        self.wing = wing
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: "ColorValue")
            button.toolTip = L10n.tr("左键收起 / 显示，右键退出")
            button.target = self
            button.action = #selector(handleClick)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.item = item
        // 语言切换后刷新 tooltip（菜单项本身每次点击现建，天然跟语言）。
        NotificationCenter.default.addObserver(
            self, selector: #selector(refreshToolTip),
            name: MenuController.languageDidChange, object: nil
        )
    }

    @objc private func refreshToolTip() {
        item?.button?.toolTip = L10n.tr("左键收起 / 显示，右键退出")
    }

    @objc private func handleClick() {
        guard let item else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            // 全屏变通方案（task-20）：不弹窗、直接系统取样，窗口留在原桌面。
            let sample = NSMenuItem(title: L10n.tr("取色"), action: #selector(sample), keyEquivalent: "")
            sample.target = self
            menu.addItem(sample)
            let studio = NSMenuItem(title: "Studio", action: #selector(openStudio), keyEquivalent: "")
            studio.target = self
            menu.addItem(studio)
            // 设置入口（task-23）：级联子菜单，与菜单栏「设置」同一套构建。
            let settings = NSMenuItem(title: L10n.tr("设置"), action: nil, keyEquivalent: "")
            settings.submenu = MenuController.shared.makeSettingsMenu()
            menu.addItem(settings)
            menu.addItem(.separator())
            let quit = NSMenuItem(title: L10n.tr("退出拾色"), action: #selector(quit), keyEquivalent: "")
            quit.target = self
            menu.addItem(quit)
            item.menu = menu
            item.button?.performClick(nil) // 弹菜单（模态跟踪，返回即关）
            item.menu = nil
            return
        }
        toggle()
    }

    /// 右键「取色」：菜单关闭后再启动取样（避免与菜单跟踪叠加）。
    @objc private func sample() {
        DispatchQueue.main.async { [weak self] in
            guard let model = self?.model else { return }
            SystemSample.start(model, mode: .pick)
        }
    }

    @objc private func openStudio() { ColorValueApp.showStudio() }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func toggle() {
        if let main = ColorValueApp.mainWindow(), main.isVisible, !main.isMiniaturized {
            // 统一为「主窗体先收、配色参考后收」（task-20 拍板，与最小化按钮一致）；
            // closeNow 含状态失配兕底（task-22），动画超时兕底见 WingPanel.syncWindow。
            main.orderOut(nil)
            if let wing {
                wing.closeNow()
            } else {
                model?.closeWing(refocus: false)
            }
        } else {
            ColorValueApp.showPicker()
        }
    }
}
