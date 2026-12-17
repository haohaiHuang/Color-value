import AppKit
import Combine
import SwiftUI

// MARK: - 主窗口几何观测（§4.1 贴边 / 左贴 / 浮层判定）

/// 观察主窗口 frame，把「主面板右边 / 左边」报给翼窗口。
/// 主面板内容为 372×760，窗口含标题栏约 392×828（§4.1）。
/// 只用 NSWindow 通知、不动 delegate：实测主窗口 delegate 被
/// SwiftUI.AppKitWindowController 占着，`delegate == nil` 永不成立、
/// 挂不上（真机调试 task-17 拖动不跟随的根因）。
@MainActor
private final class MainGeometry: NSObject {
    var onFrame: ((NSRect) -> Void)?
    /// 主面板成为 key 窗口（被点击）时回调，供翼窗口重新抬到其上方（§3.3）。
    var onMainBecameKey: (() -> Void)?
    private weak var observedWindow: NSWindow?

    /// 跟随当前主窗口挂载：主窗被关闭后重新创建会是新对象，旧 `attached` 布尔
    /// 只挂一次会挂在已销毁的窗上，红绿灯关闭联动就失效。
    func attach(_ window: NSWindow) {
        guard observedWindow !== window else { return }
        let center = NotificationCenter.default
        // 只留几何/聚焦观察（需要绑定具体窗口）；关闭 / 最小化收翼走 WingPanel 的全局监听。
        center.removeObserver(self, name: NSWindow.didMoveNotification, object: nil)
        center.removeObserver(self, name: NSWindow.didResizeNotification, object: nil)
        center.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        observedWindow = window
        center.addObserver(self, selector: #selector(windowMoved(_:)),
                           name: NSWindow.didMoveNotification, object: window)
        center.addObserver(self, selector: #selector(windowMoved(_:)),
                           name: NSWindow.didResizeNotification, object: window)
        center.addObserver(self, selector: #selector(windowBecameKey(_:)),
                           name: NSWindow.didBecomeKeyNotification, object: window)
    }

    @objc private func windowMoved(_ notification: Notification) {
        report(notification)
    }

    @objc private func windowBecameKey(_ notification: Notification) {
        onMainBecameKey?()
    }

    private func report(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        onFrame?(window.frame)
    }
}

// MARK: - 翼窗口控制器（§4 贴边三态 + 动效 + Esc + 焦点回主面板）

/// 贴边时用 `NSWindow.move(to:)` 换侧 / 改 x 不做动画；打开、收起、浮层态移动
/// 都走 `.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.22)`（收起 0.16，§3.3）。
/// 事件监视只在展开时挂、收起即摘；系统取色与取色面板收起时让路（§4.2）。
@MainActor
final class WingPanel: NSObject {
    private static let closeDuration = 0.16
    private static let openDuration = 0.22
    private static let timing = (0.3, 0.7, 0.2, 1.0)

    private let model: PanelModel
    private let geometry = MainGeometry()
    private var wingWindow: NSWindow?
    private var localMonitor: Any?
    /// 主面板窗口 frame（判定贴边用）。
    private var mainFrame = NSRect.zero
    /// 上次布局的贴边判定结果。
    private var lastSide: Side = .right
    /// 拖动跟进合并标记：高频 didMove 每 runloop 至多重算一次（残影修复，task-18）。
    private var followPending = false
    /// 收起进行中：拒收 sink 的几何同步，窗口只走收起动画路径（task-30）。
    private var closing = false
    /// 高度切换的两段序列（上移 → 长高）进行中，防 sink 重入（task-30 §6）。
    private var transitioning = false
    /// 屏幕底部上移前的主窗口原点（非 nil = 发生过上移，收起后需回位）。
    private var preShiftOrigin: NSPoint?
    /// 上移期间用户拖动过主窗口 → 收起时不回位（§6「拖动过不回位」）。
    private var userDragged = false
    /// 本控制器驱动主窗帧的截止时间；此前的 didMove / didResize 不算用户拖动。
    private var ourFramesUntil = Date.distantPast
    /// 最近一次见到的主窗帧（拖动检测基准）。
    private var lastMainFrame = NSRect.zero
    /// 收起后是否要把 app 拉回前台（只给 Esc / × 这类 refocus 收起；隐藏主面板收起不抢焦点）。
    private var activateAfterClose = false
    /// 已消费的 refocus 信号值（`closeWing(refocus:true)` 会 bump）。
    private var lastRefocusTick = 0

    /// 系统「减弱动态效果」：位移与高度直接跳到目标值，只留淡入淡出（§8）。
    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private enum Side {
        case right, left, overlay
    }

    init(model: PanelModel) {
        self.model = model
        super.init()
        // 兜底（真机反馈红钮关闭联动失效）：主窗换成新 NSWindow 实例时 MainGeometry
        // 的窗口专属观察可能挂不到；全局监听任何「非设置窗的 titled 窗」关闭 / 最小化即收翼。
        let center = NotificationCenter.default
        for name in [NSWindow.willCloseNotification, NSWindow.willMiniaturizeNotification] {
            center.addObserver(self, selector: #selector(mainWindowGoingAway(_:)),
                               name: name, object: nil)
        }
        model.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                // 任何发布都同步（几何观测 + 翼开合由 wingOpen 驱动）；
            // 贴边重算内部有 placement != frame 守卫，色值变化不会造成窗口抖动。
                self.syncWindow()
            }
            .store(in: &cancellables)
    }

    private var cancellables = Set<AnyCancellable>()

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// 主窗（titled、非设置窗口、非附着面板自身）即将关闭 / 最小化 → 立即收翼。
    @objc private func mainWindowGoingAway(_ notification: Notification) {
        // 附着面板是 borderless，本来就过不了 titled 过滤，无需再判 wingWindow。
        guard let window = notification.object as? NSWindow,
              window.styleMask.contains(.titled),
              window.identifier != ColorValueApp.settingsWindowID else { return }
        closeNow()
    }

    // 开着翼退出进程时监听随进程回收；正常关闭路径在 syncWindow 里摘监听。

    // MARK: 开合

    private func open() {
        model.keyboardNav = false
        attachMonitors()

        let panel = makePanel()
        wingWindow = panel
        panel.alphaValue = 0

        if let main = mainWindow() {
            mainFrame = main.frame
            geometry.onFrame = { [weak self] frame in
                guard let self else { return }
                // S6 拖动检测：上移结束后（ourFramesUntil 之后）主窗 Y 仍在变 = 用户拖动；
                // 拖动过则收起时不回位。X 方向的拖动不影响垂直回位。
                if Date() > self.ourFramesUntil,
                   self.preShiftOrigin != nil,
                   abs(frame.origin.y - self.lastMainFrame.origin.y) > 0.5 {
                    self.userDragged = true
                }
                self.lastMainFrame = frame
                self.mainFrame = frame
                // 拖动时 didMove 可达 120Hz，逐次整窗重绘会出残影；
                // 合并到每 runloop 至多一次，且平移不重绘（见 applyGeometry）。
                guard !self.followPending else { return }
                self.followPending = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.followPending = false
                    self.syncWindow()
                }
            }
            // 挂几何观测（通知方式，不动 SwiftUI 占用的 delegate）。
            geometry.attach(main)
        }

        let placement = targetFrame()
        lastSide = side(of: placement)
        panel.setFrame(placement, display: false)
        panel.makeKeyAndOrderFront(nil)
        // §3.3：展开翼盖在主面板之上（浮层态必须），但保持 .normal 层级
        // 不压其他 App（用户反馈：不置顶）。
        if let main = mainWindow() {
            panel.order(.above, relativeTo: main.windowNumber)
        } else {
            panel.orderFrontRegardless()
        }
        // 点主面板会把它升到翼之上，主面板成为 key 窗口时把翼重新抬回上方。
        geometry.onMainBecameKey = { [weak self] in
            self?.raiseWingAboveMain()
        }
        // §4 openMotion：从主面板一侧滑出 slideOffset(8) + opacity 0→1（减弱动态只淡入）。
        var startPlacement = targetFrame()
        if !reduceMotion {
            switch side(of: startPlacement) {
            case .right: startPlacement.origin.x -= PanelToken.Motion.slideOffset
            case .left: startPlacement.origin.x += PanelToken.Motion.slideOffset
            case .overlay: break
            }
            panel.setFrame(startPlacement, display: false)
        }
        animate(Self.openDuration) {
            panel.alphaValue = 1
            panel.setFrame(self.targetFrame(), display: true)
        }
    }

    private func raiseWingAboveMain() {
        guard let panel = wingWindow, let main = mainWindow() else { return }
        panel.order(.above, relativeTo: main.windowNumber)
    }

    private func close(refocus: Bool) {
        model.closeWing(refocus: refocus)
    }

    /// 立即收起（task-22 加固）：close 置位后不等 sink、直接驱动一次 syncWindow。
    /// 兑住「wingOpen 已是 false 但窗口还在」的失配态——此时 close 的 guard 会空过，
    /// 仅靠 sink 永远收不掉窗口（最小化联动失效的疑似机理）。
    func closeNow() {
        close(refocus: false)
        syncWindow()
    }

    /// 模型状态变化时的落地：开 = 上移 / 高度联动序列 + 跟随；收 = 收起动画。
    private func syncWindow() {
        // 收起动画（~160ms）期间的打开/关闭请求直接落在 model 上，
        // 落地时以 model.wingOpen 为准重开或保持收起——最后一次操作生效（审计 08）。
        guard !closing else { return }
        if model.refocusTick != lastRefocusTick {
            lastRefocusTick = model.refocusTick
            activateAfterClose = true
        }
        guard let panel = wingWindow else {
            if model.wingOpen {
                // 先写高度状态再建窗（§3）：面板首帧即目标 H，避免先 525 再长高。
                transitionHeight(to: model.aux)
                open()
            }
            return
        }
        guard !model.wingOpen else {
            transitionHeight(to: model.aux)
            applyGeometry(panel, animated: true)
            return
        }
        closePanel(panel)
    }

    // MARK: 布局（§4.1）

    /// 目标 frame：右贴 / 左贴 / 浮层 top184 与水平居中内缩 10。
    /// §4.1 判定阈值 360：右贴 = 右侧可用宽 ≥ 360；否则左贴 = 左侧可用宽 ≥ 360；两侧都不够才浮层。
    private func targetFrame() -> NSRect {
        let wing = PanelToken.Wing.self
        let height = wingHeight()
        let size = NSSize(width: wing.width, height: height)
        let screen = (NSScreen.screens.first { $0.frame.intersects(mainFrame) }
            ?? NSScreen.main)
        let gap = PanelToken.Component.attachedPanel.gapToMain
        // 审计 G3：不再用 1710×1074 硬编码兜底；取不到屏幕就退回主窗旁的原始位置。
        guard let visible = screen?.visibleFrame else {
            return NSRect(x: mainFrame.maxX + gap, y: mainFrame.maxY - size.height,
                          width: size.width, height: size.height)
        }

        guard !mainFrame.isEmpty else {
            return NSRect(x: 0, y: 0, width: size.width, height: size.height)
        }

        // 水平可用宽取屏幕可视区（排除菜单栏 / Dock）的左右边界，不能误用 Y 坐标。
        let rightSpace = visible.maxX - mainFrame.maxX
        let leftSpace = mainFrame.minX - visible.minX

        // 翼顶边对齐主面板**内容区**顶边（原型 wing top:0；窗口标题栏不计入）。
        // 窗口 style 含 fullSizeContentView（32783），contentRect 不扣标题栏；
        // contentLayoutRect 原点不可靠（实测返回 0,0），只取其高度算标题栏差：
        // 白卡片顶边 = 窗口底边 + 内容高 = frame.minY + layout.height。
        let contentTop = mainWindow().map { win -> CGFloat in
            let layoutHeight = win.contentLayoutRect.height
            if layoutHeight > 0 {
                return win.frame.minY + layoutHeight
            }
            return win.frame.maxY - 28
        } ?? mainFrame.maxY - 28
        let wingY = contentTop - size.height

        if rightSpace >= wing.need {
            return NSRect(x: mainFrame.maxX + gap, y: wingY,
                          width: size.width, height: size.height)
        }
        if leftSpace >= wing.need {
            return NSRect(x: mainFrame.minX - gap - wing.width, y: wingY,
                          width: size.width, height: size.height)
        }
        // 浮层：顶边 = 内容区顶边下方 184（§4.1，避开入口）；水平居中内缩 10 = (372−352)/2。
        return NSRect(
            x: mainFrame.minX + wing.overlayInsetX,
            y: contentTop - wing.overlayTop - size.height,
            width: size.width,
            height: size.height
        )
    }

    /// 附着面板高 H = max(主面板内容高, 当前面板自然高)（§3 `heightRule`），
    /// 封顶屏幕可视高；收起期间（heightAux nil）回基础高。
    private func wingHeight() -> CGFloat {
        PanelModel.targetContentHeight(aux: model.heightAux)
    }

    private func side(of frame: NSRect) -> Side {
        guard !mainFrame.isEmpty else { return .right }
        let gap = PanelToken.Component.attachedPanel.gapToMain
        if abs(frame.minX - (mainFrame.maxX + gap)) < 0.5 { return .right }
        if abs(frame.minX - (mainFrame.minX - gap - PanelToken.Wing.width)) < 0.5 { return .left }
        return .overlay
    }

    /// 打开 / 浮层态移动走 0.22s；贴边换侧 / 改 x 不做动画（§3.3、§4.1）。
    private func applyGeometry(_ panel: NSWindow, animated: Bool) {
        guard let main = mainWindow() else { return }
        mainFrame = main.frame
        let placement = targetFrame()
        let newSide = side(of: placement)
        guard placement != panel.frame else { return }
        // 尺寸会变（aux 切换 / 主面板行数变化，§3 高度联动）：不能"纯平移"，
        // 尺寸变了就 setFrame（贴边 / 浮层动画同源，task-30 细调节奏）。
        let sizeChanged = abs(placement.size.width - panel.frame.size.width) > 0.5
            || abs(placement.size.height - panel.frame.size.height) > 0.5

        let duration = sizeChanged
            ? (placement.size.height > panel.frame.size.height
                ? Self.openDuration : Self.closeDuration)
            : 0
        if animated, !reduceMotion {
            if newSide == .overlay || lastSide == .overlay {
                animate(Self.openDuration) {
                    panel.setFrame(placement, display: true)
                }
            } else if sizeChanged {
                // §4 syncRule：随主面板高度同周期（展开 220 / 收起 160，motion.easing）。
                animate(duration) {
                    panel.setFrame(placement, display: true)
                }
            } else {
                // 纯平移（尺寸不变）：只挪原点、不强制重绘。
                panel.setFrameOrigin(placement.origin)
            }
        } else if sizeChanged {
            panel.setFrame(placement, display: true)
        } else {
            panel.setFrameOrigin(placement.origin)
        }
        lastSide = newSide
    }

    // MARK: 面板

    private func makePanel() -> NSWindow {
        let content = NSHostingView(
            rootView: AuxRootView(model: model)
            // 翼自身外观（token 动态色）跟随系统，与主面板同一套；
            // 色板内容色才随「明/暗」切换（§1、原型 dark = 系统外观）。
        )
        // 无边框窗口默认 canBecomeKey == false → HEX 输入框拿不到键盘焦点（审计 09 真机实测无法键入）。
        let panel = KeyableBorderlessWindow(
            contentRect: content.frame, styleMask: [.borderless], backing: .buffered, defer: false
        )
        panel.contentView = content
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // 全屏空间也显示且置顶（task-17/18）：增补式设置（保留 AppKit 默认位），
        // 不用整体赋值；floating 层压过全屏 App，与主面板同层、内部相对次序仍由 order 保证。
        panel.collectionBehavior.subtract(.fullScreenNone)
        panel.collectionBehavior.insert([.canJoinAllSpaces, .fullScreenAuxiliary])
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .none
        return panel
    }

    // 点应用外/点主面板不收翼（用户口径）：收起只走入口按钮 / 翼内 × / 本 app 内 Esc /
    // 主窗关闭或最小化（全局监听）；失焦不再触发收起。

    // MARK: Esc / 焦点（§4.2）

    private func attachMonitors() {
        detachMonitors()
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
            [weak self] event in
            guard let self else { return event }
            if event.keyCode == 48 { self.model.keyboardNav = true } // Tab → 进入键盘导航
            // 主面板 HEX 编辑中 Esc 归输入框取消，不关翼。
            if self.model.hexEditing { return event }
            guard event.keyCode == 53 else { return event } // Esc
            if self.model.infoOpen {
                self.model.infoOpen = false
                return nil
            }
            if self.model.styleOpen {
                self.model.styleOpen = false
                return nil
            }
            // 系统取色期间 Esc 归系统取样器取消（审计 09：优先取消取样）。
            if self.model.sampling { return event }
            if self.model.wingOpen {
                self.close(refocus: true)
                return nil
            }
            return event
        }
    }

    private func detachMonitors() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    // MARK: 工具

    private func mainWindow() -> NSWindow? {
        ColorValueApp.mainWindow()
    }

    private func animate(
        _ duration: TimeInterval,
        animations: @escaping () -> Void,
        completion: (() -> Void)? = nil
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.allowsImplicitAnimation = true
            context.timingFunction = CAMediaTimingFunction(
                controlPoints: Float(Self.timing.0), Float(Self.timing.1),
                Float(Self.timing.2), Float(Self.timing.3)
            )
            animations()
        } completionHandler: {
            completion?()
        }
    }
}

// MARK: - 收起与高度联动序列（task-30 §3/§4/§6；同文件扩展以满足 type_body_length）

extension WingPanel {
    /// 收起：面板淡出 +（非减弱动态）反向滑动；主面板同步缩回（closeDuration）；
    /// 缩回完成后回到上移前位置（先缩回再回位，用户拖动过则不回位）。
    fileprivate func closePanel(_ panel: NSWindow) {
        guard !closing else { return }
        closing = true
        detachMonitors()

        // 高度缩回与面板收起同周期开始（§4 syncRule：收起与缩回用 closeDuration）。
        // 收起不做上移序列（只缩回；回位在动画完成后）。
        transitionHeight(to: nil)

        // 面板：淡出 + 反向滑回主面板一侧（收起反向；§4 closeMotion 不改面板高度）。
        var closingFrame = panel.frame
        switch side(of: panel.frame) {
        case .right: closingFrame.origin.x -= PanelToken.Motion.slideOffset
        case .left: closingFrame.origin.x += PanelToken.Motion.slideOffset
        case .overlay: break
        }
        if reduceMotion {
            // 减弱动态：位移直接跳到目标值，只留淡出。
            panel.setFrame(closingFrame, display: true)
            animate(Self.closeDuration) {
                panel.alphaValue = 0
            }
        } else {
            animate(Self.closeDuration) {
                panel.alphaValue = 0
                panel.setFrame(closingFrame, display: true)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDuration) { [weak self, weak panel] in
            guard let self, let panel, panel === self.wingWindow else {
                return
            }
            panel.orderOut(nil)
            self.wingWindow = nil
            // 收起完成必须复位，否则 syncWindow 的 `guard !closing` 让后续开面板全部失效（真机阻塞 1）。
            self.closing = false
            self.finishClosed()
        }
        // 超时兑底（task-20）：主窗体先 orderOut 时动画完成回调可能不跑
        // （task-17 实测翼残留的机理），0.31s 后强制落地；不 activate，
        // 避免隐藏工具后反把焦点抢回本 app。两个路径由 wingWindow 同一守卫互斥。
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDuration + 0.15) { [weak self, weak panel] in
            guard let self, let panel, panel === self.wingWindow else {
                return
            }
            panel.orderOut(nil)
            self.wingWindow = nil
            self.closing = false
            self.finishClosed()
        }
    }

    /// 收起落地：先按最新意图处理重开（收起期间来的打开请求不丢，审计 08）；
    /// 否则做回位；只有 refocus 收起（Esc / ×）才把 app 激活回前台——
    /// 菜单栏隐藏主面板 / 最小化收起都不抢其他应用焦点。
    fileprivate func finishClosed() {
        if model.wingOpen {
            activateAfterClose = false
            transitionHeight(to: model.aux)
            open()
            return
        }
        finishShiftRestore()
        if activateAfterClose {
            activateAfterClose = false
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// 收起后回位（§6：先缩回，再在 closeDuration 后回到原位；拖动过则不回位）。
    fileprivate func finishShiftRestore() {
        guard let pre = preShiftOrigin else { return }
        preShiftOrigin = nil
        guard !userDragged, let main = mainWindow() else {
            userDragged = false
            return
        }
        userDragged = false
        ourFramesUntil = Date().addingTimeInterval(Self.closeDuration + 0.06)
        animate(Self.closeDuration) {
            main.setFrameOrigin(NSPoint(x: main.frame.origin.x, y: pre.y))
        }
    }

    /// §3 / §4 高度联动 + §6 屏幕底部序列：目标 H 变化时——可能先一起上移差值
    /// （closeDuration），再拉长（openDuration）；不需上移则直接与面板同周期长高；
    /// 收起（target nil）只缩回。减弱动态：位移与高度直接跳。
    fileprivate func transitionHeight(to target: PanelModel.Aux?) {
        if target == nil {
            // 收起：直接缩回（不走上移序列）；中止进行中的上移序列。
            transitioning = false
            if model.heightAux != nil { applyHeight(nil, duration: Self.closeDuration) }
            return
        }
        guard !transitioning, model.heightAux != target else { return }
        let targetH = PanelModel.targetContentHeight(aux: target)
        let currentH = PanelModel.targetContentHeight(aux: model.heightAux)
        let duration = targetH > currentH ? Self.openDuration : Self.closeDuration
        let apply = { [weak self] in
            guard let self else { return }
            self.transitioning = false
            self.applyHeight(target, duration: duration)
        }
        guard !reduceMotion, let main = mainWindow() else {
            apply()
            return
        }
        // §6：目标位置会伸到屏幕可视下沿之下 → 先上移差值，再长高。
        let windowH = targetH + 28 // 窗口高 = 内容高 + 标题栏 28（task-26）
        let targetMinY = main.frame.maxY - windowH
        let visible = (main.screen ?? NSScreen.main)?.visibleFrame
        let overflow = (visible.map { $0.minY - targetMinY } ?? 0)
        guard overflow > 0.5 else {
            apply()
            return
        }
        if preShiftOrigin == nil {
            preShiftOrigin = main.frame.origin
            userDragged = false
        }
        transitioning = true
        ourFramesUntil = Date().addingTimeInterval(Self.closeDuration + 0.06)
        animate(Self.closeDuration) {
            main.setFrameOrigin(NSPoint(
                x: main.frame.origin.x,
                y: main.frame.origin.y + overflow
            ))
        }
        // ② 上移完成后再长高（openDuration）；用最新 aux 重入
        // （上移期间 aux 可能再变 / 已收起）。
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDuration) { [weak self] in
            guard let self else { return }
            self.transitioning = false
            guard self.model.wingOpen else { return }
            self.transitionHeight(to: self.model.aux)
        }
    }

    /// 写入高度状态（§3 syncRule）：只写模型，由 ContentView frame + `.contentSize` 驱动窗口
    /// （顶边固定往下长，task-26）。**不能包 `withAnimation`**：实测（真机探针）被动画包裹的
    /// 内容高变化不会触发 SwiftUI 改窗口 frame——窗口停旧高、内容被压在里面整体上移（真机阻塞 2）。
    /// 代价：高度变化瞬时到位（面板自身的滑入/淡出 220/160ms 仍保留）。
    fileprivate func applyHeight(_ target: PanelModel.Aux?, duration: Double) {
        model.heightAux = target
        if let target { model.renderAux = target }
        ourFramesUntil = Date().addingTimeInterval(duration / 1000 + 0.06)
    }
}

// MARK: - 附着面板根视图（§6.1 互斥 + S5 交叉淡化）

/// 按 `model.renderAux` 渲染面板内容（收起后保留原内容，淡出期不闪回）；
/// 页签切换 / 对比度↔配色参考互斥时原位交叉淡化 180ms（S5 / §8 fadeDuration）。
private struct AuxRootView: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        ZStack(alignment: .top) {
            switch model.renderAux {
            case .contrast:
                ContrastPanelView(model: model)
                    .id("contrast")
            case .palette:
                PaletteWingView(model: model)
                    .id("palette")
            case .none:
                // 收起后 renderAux 保留原值，不进此分支；兑底防闪。
                Color.clear
            }
        }
        .transition(.opacity)
        // frame 必须确定：收起后 heightAux 已回 nil，用 renderAux 保持原内容高
        // （窗口此时仍是旧高度，淡出期不闪缩）；打开时两者相等。
        .frame(
            width: PanelToken.Wing.width,
            height: PanelModel.targetContentHeight(aux: model.renderAux),
            alignment: .top
        )
        .id(model.renderAux)
        // S5：内容切换 = 原位交叉淡化（开 / 收起的淡入淡出走窗口 alpha，不叠加）；
        // 时长 180ms，曲线用 motion.easing（§4 syncRule）。
        .animation(
            .timingCurve(
                PanelToken.Motion.easing[0], PanelToken.Motion.easing[1],
                PanelToken.Motion.easing[2], PanelToken.Motion.easing[3],
                duration: 0.18
            ),
            value: model.renderAux
        )
    }
}

/// 可成 key 的无边框窗（附着面板）：否则 borderless 默认拒绝 key，HEX 输入框无法键入。
final class KeyableBorderlessWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}
