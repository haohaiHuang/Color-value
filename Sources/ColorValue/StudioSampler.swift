import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit

@MainActor
final class StudioSampler {
    typealias RGB = ColorFormat.RGB
    enum Action {
        case pick(RGB, pin: Bool)
        case pair(RGB, RGB)
        case region(NSImage, NSRect, audit: Bool)
        case failure(String)
    }

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var shortcut: (() -> Void)?
    private var overlay: NSWindow?
    private var hidden: [NSWindow] = []
    private var loading = false
    var presenting: Bool { loading || overlay != nil }

    // Carbon's registered hot keys work outside the app without monitoring keystrokes.
    func registerShortcut(_ action: @escaping () -> Void) -> Bool {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let status = InstallEventHandler(target, { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                    EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == 0x43565354, key.id == 1 else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated {
                Unmanaged<StudioSampler>.fromOpaque(userData).takeUnretainedValue().shortcut?()
            }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { return false }
        let key = EventHotKeyID(signature: 0x43565354, id: 1)
        guard RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(cmdKey | optionKey), key, target, 0, &hotKey) == noErr else {
            if let handler { RemoveEventHandler(handler) }
            handler = nil
            return false
        }
        shortcut = action
        return true
    }

    isolated deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }

    func freeze(_ onAction: @escaping (Action) -> Void) {
        guard !presenting,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main,
              let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
        loading = true
        Task { [self] in
            defer { loading = false }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == id.uint32Value }) else {
                    onAction(.failure(studioText("显示器已断开，请重新选择。", "Display disconnected. Try again.")))
                    return
                }
                let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
                let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
                let config = SCStreamConfiguration()
                config.width = Int(screen.frame.width * screen.backingScaleFactor)
                config.height = Int(screen.frame.height * screen.backingScaleFactor)
                config.showsCursor = false
                config.colorSpaceName = CGColorSpace.sRGB
                let cg = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                let view = FrozenView(frame: NSRect(origin: .zero, size: screen.frame.size))
                view.configure(cg)
                view.complete = { [weak self, weak view] result in
                    if case .pick(_, pin: _) = result, view?.collecting == true {
                        if let result { onAction(result) }
                        return
                    }
                    self?.dismiss()
                    if let result { onAction(result) }
                }
                present(view, at: screen.frame)
            } catch {
                onAction(.failure(studioText("无法冻结屏幕。请在系统设置的「隐私与安全性 → 屏幕与系统录音」中允许拾色，或直接导入图片。", "Capture unavailable. Allow ColorValue in Privacy & Security → Screen & System Audio Recording, or import an image.") + "\n" + error.localizedDescription))
            }
        }
    }

    func preview(_ image: NSImage?, at frame: NSRect) {
        dismiss()
        guard let image else { return }
        hidden = NSApp.orderedWindows.filter { $0.isVisible && $0.styleMask.contains(.titled) }
        hidden.forEach { $0.orderOut(nil) }
        let view = ProofView(frame: NSRect(origin: .zero, size: frame.size))
        view.image = image
        view.imageScaling = .scaleAxesIndependently
        view.closeProof = { [weak self] in self?.dismiss() }
        present(view, at: frame)
    }

    private func present(_ view: NSView, at rect: NSRect) {
        let panel = KeyableBorderlessWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hasShadow = false
        panel.acceptsMouseMovedEvents = true
        panel.contentView = view
        overlay = panel
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
    }

    private func dismiss() {
        overlay?.orderOut(nil)
        overlay?.contentView = nil
        overlay = nil
        for window in hidden.reversed() { window.orderFront(nil) }
        hidden.first?.makeKeyAndOrderFront(nil)
        hidden.removeAll()
    }
}

private final class ProofView: NSImageView {
    var closeProof: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) { closeProof?() }
    override func keyDown(with event: NSEvent) { closeProof?() }
    override func rightMouseDown(with event: NSEvent) { closeProof?() }
}

private final class FrozenView: NSView {
    var complete: ((StudioSampler.Action?) -> Void)?
    private var image = NSImage()
    private var bitmap: NSBitmapImageRep?
    private var pointer = CGPoint.zero
    private var start: CGPoint?
    private var radius = 5
    private var comparing = false
    private var first: ColorFormat.RGB?
    private(set) var collecting = false
    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }

    func configure(_ cg: CGImage) {
        bitmap = NSBitmapImageRep(cgImage: cg)
        image = NSImage(cgImage: cg, size: bounds.size)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window { pointer = convert(window.mouseLocationOutsideOfEventStream, from: nil) }
    }

    private var scale: CGFloat { CGFloat(bitmap?.pixelsWide ?? 1) / max(bounds.width, 1) }
    private var selection: NSRect {
        guard let start else { return .zero }
        return NSRect(x: min(start.x, pointer.x), y: min(start.y, pointer.y),
                      width: abs(start.x - pointer.x), height: abs(start.y - pointer.y)).intersection(bounds)
    }

    private var picked: ColorFormat.RGB? {
        guard let bitmap, let c = bitmap.colorAt(x: min(bitmap.pixelsWide - 1, max(0, Int(pointer.x * scale))),
                                                   y: min(bitmap.pixelsHigh - 1, max(0, Int(pointer.y * scale))))?.usingColorSpace(.sRGB) else { return nil }
        return ColorFormat.RGB(Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()),
                               Int((c.blueComponent * 255).rounded()))
    }

    override func mouseMoved(with event: NSEvent) {
        pointer = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseDown(with event: NSEvent) {
        mouseMoved(with: event)
        start = pointer
    }
    override func mouseUp(with event: NSEvent) {
        mouseMoved(with: event)
        defer { start = nil }
        let rect = selection
        if rect.width >= 4, rect.height >= 4, let window,
           let crop = bitmap?.cgImage?.cropping(to: rect.applying(.init(scaleX: scale, y: scale)).integral) {
            complete?(.region(NSImage(cgImage: crop, size: rect.size),
                              window.convertToScreen(convert(rect, to: nil)), audit: false))
        } else if let picked {
            if comparing {
                if let first { complete?(.pair(first, picked)) }
                else { first = picked }
            } else {
                collecting = event.modifierFlags.contains(.shift)
                complete?(.pick(picked, pin: false))
            }
        }
    }
    override func rightMouseDown(with event: NSEvent) { complete?(nil) }
    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Escape: complete?(nil)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            collecting = false
            if let picked { complete?(.pick(picked, pin: true)) }
        case kVK_ANSI_A:
            if let window { complete?(.region(image, window.frame, audit: true)) }
        case kVK_ANSI_C:
            comparing.toggle()
            first = nil
            needsDisplay = true
        default: break
        }
    }
    override func scrollWheel(with event: NSEvent) {
        radius = min(14, max(2, radius + (event.scrollingDeltaY > 0 ? -1 : 1)))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        image.draw(in: bounds, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        if !selection.isEmpty {
            let mask = NSBezierPath(rect: bounds)
            mask.append(NSBezierPath(rect: selection))
            mask.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(0.32).setFill()
            mask.fill()
            NSColor.white.setStroke()
            NSBezierPath(rect: selection).stroke()
        }
        guard let picked else { return }
        let x = pointer.x + 164 > bounds.maxX ? pointer.x - 154 : pointer.x + 22
        let y = max(8, min(bounds.height - 176, pointer.y - 66))
        let box = NSRect(x: x, y: y, width: 132, height: 164)
        NSColor.black.withAlphaComponent(0.9).setFill()
        NSBezierPath(roundedRect: box, xRadius: 13, yRadius: 13).fill()
        let size = 116 / CGFloat(radius * 2 + 1)
        let lens = NSRect(x: x + 8, y: y + 8, width: 116, height: 116)
        let source = NSRect(x: (floor(pointer.x * scale) - CGFloat(radius)) / scale,
                            y: bounds.height - (floor(pointer.y * scale) + CGFloat(radius + 1)) / scale,
                            width: CGFloat(radius * 2 + 1) / scale, height: CGFloat(radius * 2 + 1) / scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.imageInterpolation = .none
        NSBezierPath(rect: lens).addClip()
        image.draw(in: lens, from: source, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        let mark = NSBezierPath(rect: NSRect(x: lens.midX - size / 2, y: lens.midY - size / 2, width: size, height: size))
        NSColor.black.setStroke()
        mark.lineWidth = 3
        mark.stroke()
        NSColor.white.setStroke()
        mark.lineWidth = 1.5
        mark.stroke()
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .medium), .foregroundColor: NSColor.white]
        (ColorFormat.hexString(picked) as NSString).draw(at: NSPoint(x: x + 36, y: y + 134), withAttributes: attrs)
        var help = studioText("单击复制   ⇧ 连取   ↩ 固定   C 对比   A 文字检查   拖动框选   Esc 退出", "Click to copy   ⇧ Collect   ↩ Pin   C Compare   A Audit   Drag to crop   Esc Exit")
        if comparing {
            help = first.map { ColorFormat.hexString($0) + "    " + Contrast.ratioText(Contrast.evaluate(fg: $0, bg: picked)) + studioText("    选择背景", "    Select background") } ?? studioText("选择前景色", "Select foreground")
        }
        let width = (help as NSString).size(withAttributes: attrs).width
        let banner = NSRect(x: bounds.midX - width / 2 - 18, y: pointer.y > bounds.height - 90 ? 26 : bounds.height - 68, width: width + 36, height: 40)
        NSColor.black.withAlphaComponent(0.84).setFill()
        NSBezierPath(roundedRect: banner, xRadius: 20, yRadius: 20).fill()
        (help as NSString).draw(at: NSPoint(x: banner.minX + 18, y: banner.minY + 11), withAttributes: attrs)
    }
}
