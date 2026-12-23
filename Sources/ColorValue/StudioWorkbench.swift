import SwiftUI
import WebKit
import UniformTypeIdentifiers

/// Keep the loaded workbench alive while the user visits the native photo and contrast tools.
struct StudioWorkbench: NSViewRepresentable {
    let studio: StudioSession
    @ObservedObject var shelf: ColorShelf

    let language: String
    var photos = false
    func makeNSView(context: Context) -> WKWebView { photos ? studio.photoBench : studio.workbench }

    func updateNSView(_ view: WKWebView, context: Context) {
        guard !view.isLoading else { return }
        WorkbenchBridge.sync(shelf, language: language, to: view)
        view.callAsyncJavaScript("window.refreshServices?.()", arguments: [:], in: nil, in: .page)
    }

    @MainActor
    static func makeView(studio: StudioSession, photos: Bool = false) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let bridge = WorkbenchBridge(studio)
        if photos { bridge.editor = Editor() }
        config.userContentController.addScriptMessageHandler(bridge, contentWorld: .page, name: "studio")
        let view = WKWebView(frame: .zero, configuration: config)
        view.addGestureRecognizer(bridge.windowPress)
        view.uiDelegate = bridge
        view.navigationDelegate = bridge
        view.allowsBackForwardNavigationGestures = false
        let resource = Bundle.main.url(forResource: photos ? "Photo-Workbench" : "Studio-Workbench", withExtension: "html")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("prototypes/Studio-Workbench.html")
        guard var page = try? String(contentsOf: resource, encoding: .utf8) else {
            let message = studioText("工作台资源缺失，请重新安装拾色。", "Workbench resources are missing. Reinstall ColorValue.")
            view.loadHTMLString("<p>\(message)</p>", baseURL: nil)
            return view
        }
        let services = bridge.importer.available.joined(separator: ",")
        let policy = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src blob: data:; font-src data:; base-uri 'none'; form-action 'none'"
        page = page.replacingOccurrences(of: "<!--LIVE-->", with: """
            <meta http-equiv="Content-Security-Policy" content="\(policy)">
            <meta name="import-token" content="desktop">
            """).replacingOccurrences(of: "<!--SERVICES-->", with: "<meta name=\"local-services\" content=\"\(services)\">")
        if studio.model.language == "en" {
            page = page.replacingOccurrences(of: #"<html lang="zh-CN">"#, with: #"<html lang="en">"#)
        }
        view.loadHTMLString(page, baseURL: nil)
        return view
    }
}

extension StudioBoard {
    @MainActor
    init?(workbenchName name: String, colors: [String]) {
        let values = colors.compactMap(ColorFormat.parseHex)
        guard values.count == DeskPalette.keys.count, values.count == colors.count else { return nil }
        let model = PanelModel()
        model.changeSource(.derive)
        model.mode = PaletteEngine.isDark(values[0]) ? .dark : .light
        model.pick = values[2]
        for (role, color) in zip(DeskPalette.roles, values) {
            model.fills[PanelModel.fillKey(model.mode, role)] = color
        }
        self.init(name: name, model: model, locks: [])
    }

    @MainActor
    var workbenchColors: [String] {
        let model = PanelModel()
        restore(model)
        let scheme = model.currentScheme
        return DeskPalette.roles.prefix(DeskPalette.keys.count).map { ColorFormat.hexString(scheme[$0]) }
    }
}

// WebKit reports the DOM target asynchronously. AppKit needs the original press even
// if the mouse has already moved. Observe it without claiming the gesture from WebKit.
private final class WindowDragPress: NSGestureRecognizer {
    private(set) var event: NSEvent?

    override func mouseDown(with event: NSEvent) {
        self.event = event
        state = .failed
    }
}

@MainActor
private final class WorkbenchBridge: NSObject, WKScriptMessageHandlerWithReply, WKUIDelegate, WKNavigationDelegate {
    var editor: Editor?
    weak var studio: StudioSession?
    let importer = StudioImport()
    let windowPress = WindowDragPress()
    private var generating = false

    init(_ studio: StudioSession) { self.studio = studio }

    static func sync(_ shelf: ColorShelf, language: String, to view: WKWebView) {
        let args: [String: Any] = [
            "language": language,
            "recentColors": shelf.recent.map(ColorFormat.hexString),
            "favorites": shelf.favorites.map(ColorFormat.hexString),
            "palettes": shelf.boards.map { [$0.name, $0.workbenchColors, $0.id.uuidString] as [Any] }
        ]
        view.callAsyncJavaScript("""
            window.setStudioLanguage?.(language)
            syncShelf(recentColors, favorites, palettes)
            """, arguments: args, in: nil, in: .page)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let studio { Self.sync(studio.shelf, language: studio.model.language, to: webView) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.targetFrame?.isMainFrame == true && action.request.url?.absoluteString == "about:blank" ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        guard frame.isMainFrame, let window = webView.window else { return nil }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        return await panel.beginSheetModal(for: window) == .OK ? panel.urls : nil
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        guard frame.isMainFrame, let window = webView.window else { return false }
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: studioText("移除", "Remove"))
        alert.addButton(withTitle: studioText("取消", "Cancel"))
        return await alert.beginSheetModal(for: window) == .alertFirstButtonReturn
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard message.frameInfo.isMainFrame, let studio, let web = message.webView,
              let body = message.body as? [String: Any], let action = body["action"] as? String
        else { return (nil, studioText("无法识别请求", "Unrecognized request.")) }
        func localProfiles() -> [[String: Any]] {
            StudioImport.localProfiles(UserDefaults.standard.array(forKey: "preview.localAgents") as? [[String: Any]] ?? [])
        }
        switch action {
        case "dragWindow":
            guard let window = web.window, let event = windowPress.event,
                  event.window === window, NSEvent.pressedMouseButtons & 1 != 0 else { return (false, nil) }
            window.performDrag(with: event)
            return (true, nil)
        case "openPicker":
            ColorValueApp.showPicker()
            return (true, nil)
        case "dialogState":
            let page: StudioPage = editor == nil ? .palette : .image
            if body["open"] as? Bool == true { studio.modalPages.insert(page) }
            else { studio.modalPages.remove(page) }
            return (true, nil)
        case "listModels":
            guard let engine = body["engine"] as? String, importer.available.contains(engine) else { break }
            do { return (["models": try await importer.listModels(engine)], nil) }
            catch { return (nil, studioText("无法读取模型列表", "Couldn’t load models.")) }
        case "getServices":
            let local = localProfiles()
            return (["available": importer.available, "local": local, "clouds": studio.previewClouds,
                     "version": studio.serviceVersion] as [String: Any], nil)
        case "saveServices":
            guard let local = body["local"] as? [[String: Any]], let clouds = body["clouds"] as? [[String: Any]] else { break }
            let safe = local.map { profile in
                var item = profile.filter { ["id","name","model","enabled"].contains($0.key) }
                if item["id"] as? String == "pi" { item["providerQualified"] = true }
                return item
            }
            UserDefaults.standard.set(safe, forKey: "preview.localAgents")
            studio.previewClouds = clouds
            studio.serviceVersion = UUID().uuidString
            return (studio.serviceVersion, nil)
        case "intro":
            return (!UserDefaults.standard.bool(forKey: "preview.intro.v1"), nil)
        case "finishIntro":
            UserDefaults.standard.set(true, forKey: "preview.intro.v1")
            if let tab = body["tab"] as? String { studio.navigate(tab == "photo" ? .image : .palette) }
            return (true, nil)
        case "guide": return (await StudioGuide.guide.open(), nil)
        case "movie": return (await StudioGuide.video.open(), nil)
        case "modelStatus": return (await StudioHelp.vision(), nil)
        case "vision":
            guard let editor else { break }
            do { return (try await editor.performPhotoAction(body, window: web.window, english: L10n.lang == "en"), nil) }
            catch { return (nil, L10n.tr(error.localizedDescription)) }
        case "copy":
            guard let text = body["text"] as? String else { break }
            let board = NSPasteboard.general
            board.clearContents()
            return (board.setString(text, forType: .string), nil)
        case "sample":
            guard !studio.model.sampling else { return (nil, nil) }
            studio.model.sampling = true
            defer { studio.model.sampling = false }
            let color: NSColor? = await withCheckedContinuation { continuation in
                NSColorSampler().show { continuation.resume(returning: $0) }
            }
            guard let rgb = color?.usingColorSpace(.sRGB) else { return (nil, nil) }
            let value = ColorFormat.RGB(Int((rgb.redComponent * 255).rounded()),
                                        Int((rgb.greenComponent * 255).rounded()),
                                        Int((rgb.blueComponent * 255).rounded()))
            studio.model.setSlot(.pick, value)
            return (ColorFormat.hexString(value), nil)
        case "selection":
            if editor != nil {
                studio.photoColor = (body["color"] as? String).flatMap(ColorFormat.parseHex)
                return (true, nil)
            }
            studio.artworkColor = (body["color"] as? String).flatMap(ColorFormat.parseHex)
            if let values = body["pair"] as? [String], values.count == 2,
               let fg = ColorFormat.parseHex(values[0]), let bg = ColorFormat.parseHex(values[1]) {
                studio.artworkPair = StudioContrastPair(foreground: fg, background: bg)
            } else {
                studio.artworkPair = nil
            }
            return (true, nil)
        case "remember", "favorite":
            guard let hex = body["color"] as? String, let color = ColorFormat.parseHex(hex) else { break }
            if action == "remember" { studio.shelf.remember(color) }
            else { studio.shelf.favorite(color) }
            return (true, nil)
        case "removeBoard":
            guard let id = body["id"] as? String,
                  let board = studio.shelf.boards.first(where: { $0.id.uuidString == id }) else { break }
            studio.shelf.remove(board)
            return (true, nil)
        case "unfavorite":
            guard let hex = body["color"] as? String, let color = ColorFormat.parseHex(hex) else { break }
            if studio.shelf.favorites.contains(color) { studio.shelf.favorite(color) }
            return (true, nil)
        case "board":
            guard let name = body["name"] as? String, let colors = body["colors"] as? [String],
                  let board = StudioBoard(workbenchName: name, colors: colors) else { break }
            studio.shelf.save(board)
            return (true, nil)
        case "save":
            guard let window = web.window, let encoded = body["png"] as? String,
                  let data = Data(base64Encoded: encoded), data.starts(with: [137,80,78,71,13,10,26,10])
            else { break }
            let panel = NSSavePanel()
            panel.title = studioText("导出 PNG", "Export PNG")
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = (body["name"] as? String ?? "拾色") + "-试色.png"
            guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return (false, nil) }
            do { try data.write(to: url, options: .atomic); return (true, nil) }
            catch { return (nil, studioText("无法写入所选位置", "Couldn’t save to the selected location.")) }
        case "generate":
            guard body["version"] as? String == studio.serviceVersion else {
                return (#"{"error":"服务设置已变更，请重新导入并确认接收方。"}"#, nil)
            }
            guard !generating, let request = body as? [String: String] else { break }
            if let engine = request["engine"], engine != "cloud" {
                guard let model = request["localModel"], localProfiles().contains(where: {
                    $0["id"] as? String == engine && $0["enabled"] as? Bool == true && $0["model"] as? String == model
                }) else { return (#"{"error":"服务设置已变更，请重新导入并确认接收方。"}"#, nil) }
            }
            generating = true
            defer { generating = false }
            do { return (try await importer.generate(request), nil) }
            catch { return (nil, studioText("无法启动截图重建，请检查服务。", "Couldn’t start screenshot import. Check your service settings.")) }
        default: break
        }
        return (nil, studioText("工作台请求无效", "Invalid workbench request."))
    }
}
