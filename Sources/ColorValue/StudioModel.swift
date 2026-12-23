import WebKit
import AppKit
import SwiftUI

func studioText(_ zh: String, _ en: String) -> String {
    L10n.lang == "en" ? en : zh
}

enum StudioPage: String, CaseIterable {
    case palette, image, contrast
    static let tabs: [Self] = [.palette, .image]

    var name: String {
        switch self {
        case .palette: studioText("模板配色", "Templates")
        case .contrast: studioText("对比修复", "Contrast")
        case .image: studioText("照片换色", "Recolor Photo")
        }
    }
}

/// Persist deliberate picks, never the transient values of a slider or a screenshot.
@MainActor
final class ColorShelf: ObservableObject {
    typealias RGB = ColorFormat.RGB
    @Published private(set) var recent: [RGB]
    var visibleRecent: [RGB] { Array(recent.prefix(6)) }
    @Published private(set) var favorites: [RGB]
    @Published private(set) var boards: [StudioBoard]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        boards = defaults.data(forKey: "studio.boards").flatMap {
            try? JSONDecoder().decode([StudioBoard].self, from: $0)
        } ?? []
        func load(_ key: String) -> [RGB] {
            var seen = Set<RGB>()
            return (defaults.stringArray(forKey: key) ?? []).compactMap(ColorFormat.parseHex)
                .filter { seen.insert($0).inserted }
        }
        recent = Array(load("studio.recent").prefix(48))
        favorites = load("studio.favorites")
    }

    func remember(_ color: RGB) {
        recent = [color] + recent.filter { $0 != color }.prefix(47)
        defaults.set(recent.map(ColorFormat.hexString), forKey: "studio.recent")
    }

    func save(_ board: StudioBoard) {
        boards.insert(board, at: 0)
        persistBoards()
    }

    func remove(_ board: StudioBoard) {
        boards.removeAll { $0.id == board.id }
        persistBoards()
    }

    private func persistBoards() {
        defaults.set(try? JSONEncoder().encode(boards), forKey: "studio.boards")
    }

    func favorite(_ color: RGB) {
        if favorites.contains(color) { favorites.removeAll { $0 == color } }
        else { favorites.insert(color, at: 0) }
        defaults.set(favorites.map(ColorFormat.hexString), forKey: "studio.favorites")
    }

    func clearRecent() {
        recent = []
        defaults.removeObject(forKey: "studio.recent")
    }
}

enum StudioExport: String, CaseIterable {
    case css = "CSS", markdown = "Markdown", swift = "SwiftUI", tokens = "Design Tokens", tailwind = "Tailwind"

    @MainActor
    func text(_ model: PanelModel) -> String {
        let scheme = model.currentScheme
        let roles = PaletteEngine.cssOrder
        func name(_ role: PaletteEngine.RoleKey) -> String {
            String((PaletteEngine.roleMeta[role]?.css ?? role.rawValue).dropFirst("--color-".count))
        }
        switch self {
        case .css: return model.cssText()
        case .markdown: return model.mdText()
        case .swift:
            let fields = roles.map { "    static let \($0.rawValue) = \(ColorFormat.swiftUIString(scheme[$0]))" }
            return "import SwiftUI\n\nenum StudioColors {\n" + fields.joined(separator: "\n") + "\n}"
        case .tokens:
            let fields = roles.map { role in
                let c = scheme[role]
                let values = [c.r, c.g, c.b].map { String(Double($0) / 255) }.joined(separator: ", ")
                return "  \"\(name(role))\": {\"$type\": \"color\", \"$value\": {\"colorSpace\": \"srgb\", \"components\": [\(values)], \"hex\": \"\(ColorFormat.hexString(c))\"}}"
            }
            return "{\n" + fields.joined(separator: ",\n") + "\n}"
        case .tailwind:
            return "@theme {\n" + roles.map {
                "  --color-\(name($0)): \(ColorFormat.hexString(scheme[$0]));"
            }.joined(separator: "\n") + "\n}"
        }
    }
}

@MainActor
final class StudioSession: ObservableObject {
    typealias RGB = ColorFormat.RGB
    let model = PanelModel()
    let shelf: ColorShelf
    let cards = StudioCards()
    let desk = DeskSession()
    lazy var photoBench = StudioWorkbench.makeView(studio: self, photos: true)
    lazy var workbench = StudioWorkbench.makeView(studio: self)
    var image: StudioImage { desk.source }
    @Published private(set) var checkingPalette = false
    private(set) var checkingArtwork = false
    var artworkPair: StudioContrastPair?
    var artworkColor: RGB?
    private let sampler = StudioSampler()
    var photoColor: RGB?
    var serviceVersion = UUID().uuidString
    var previewClouds: [[String: Any]] = []
    var returnPage = StudioPage.palette
    @Published var modalPages: Set<StudioPage> = []
    @Published var page = StudioPage.palette
    @Published var issue: String?
    @Published private(set) var shortcutLabel = ""

    init(shelf: ColorShelf = ColorShelf()) {
        self.shelf = shelf
        cards.onEdit = { [weak self] color in
            guard let self else { return }
            self.show(.palette)
            self.workbench.callAsyncJavaScript("change(color)", arguments: ["color": ColorFormat.hexString(color)], in: nil, in: .page)
        }
        cards.onCompare = { [weak self] in self?.compare($0, $1) }
        shortcutLabel = sampler.registerShortcut { [weak self] in self?.sample() } ? "   ⌥⌘C" : ""
    }

    func show(_ target: StudioPage) {
        navigate(target)
        ColorValueApp.showStudio()
    }

    func navigate(_ target: StudioPage) {
        guard target != page else { return }
        checkingArtwork = page == .palette && target == .contrast
        checkingPalette = target == .contrast && !checkingArtwork
        if checkingArtwork {
            if let pair = artworkPair {
                model.setSlot(.front, pair.foreground)
                model.setSlot(.back, pair.background)
            } else if let artworkColor {
                model.setSlot(.front, artworkColor)
            }
        } else if checkingPalette, let palette = desk.board?.palette {
            model.setSlot(.front, palette[4])
            model.setSlot(.back, palette[0])
        }
        page = target
    }

    func select(_ color: RGB) {
        desk.editColor(color)
        shelf.remember(color)
    }

    func derive(_ seed: StudioSeed) {
        desk.useCards(seed)
        show(.palette)
        let colors = [seed.background, seed.foreground, seed.accent].compactMap { $0 }.map(ColorFormat.hexString)
        workbench.callAsyncJavaScript("applySeed(colors)", arguments: ["colors": colors], in: nil, in: .page)
    }

    func compare(_ fg: RGB, _ bg: RGB) {
        model.setSlot(.front, fg)
        model.setSlot(.back, bg)
        checkingPalette = false
        checkingArtwork = false
        if page != .contrast { returnPage = page }
        page = .contrast
        ColorValueApp.showStudio()
    }

    func pinSelected() {
        if let color = page == .image ? photoColor : page == .palette ? artworkColor : desk.current { cards.pin(color) }
    }

    func repairArtwork(_ pair: StudioContrastPair) {
        guard checkingArtwork, let previous = artworkPair else { return }
        artworkPair = pair
        let colors = [previous.foreground, previous.background, pair.foreground, pair.background]
        workbench.callAsyncJavaScript("repairArtwork(...colors)",
                                     arguments: ["colors": colors.map(ColorFormat.hexString)], in: nil, in: .page)
    }

    func pin() {
        shelf.remember(model.pick)
        cards.pin(model.pick)
    }

    func sample(pin: Bool = false, collect: Bool = false) {
        guard !sampler.presenting else { return }
        SystemSample.start(model, mode: .pick) { [weak self] color in
            guard let self else { return }
            shelf.remember(color)
            model.copy("studio-hex", ColorFormat.hexString(color))
            if pin { cards.pin(color) }
            if collect {
                DispatchQueue.main.async { [weak self] in self?.sample(collect: true) }
            }
        }
    }

    func freeze() {
        guard !model.sampling else { return }
        sampler.freeze { [weak self] action in
            guard let self else { return }
            switch action {
            case .pick(let color, let pin):
                model.setSlot(.pick, color)
                shelf.remember(color)
                model.copy("studio-hex", model.pickHex)
                if pin { cards.pin(color) }
            case .pair(let fg, let bg):
                shelf.remember(bg)
                shelf.remember(fg)
                compare(fg, bg)
            case .region(let shot, let frame, let audit):
                image.load(shot, name: studioText("屏幕快照", "Screen capture"))
                image.auditOnLoad = audit
                image.onOverlay = { [weak self] preview in
                    self?.sampler.preview(preview, at: frame)
                }
                show(.image)
            case .failure(let message):
                show(.image)
                issue = message
            }
        }
    }

}

#if canImport(FoundationModels)
import FoundationModels
#endif

/// The local model only proposes editing operations. The color engine computes
/// the actual RGB values and validates the result before the user applies it.
@MainActor
enum StudioAssistant {
    static var available: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return SystemLanguageModel.default.availability == .available
        }
        #endif
        return false
    }

    static func interpret(_ prompt: String, color: ColorFormat.RGB) async -> String? {
        #if canImport(FoundationModels)
        guard #available(macOS 26.0, *), available else { return nil }
        let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: """
        Translate the requested color adjustment into a comma-separated subset of these operations only:
        softer, darker, brighter, vivid, warmer, cooler, white background, black background, body text, AA, AAA.
        Use body text only when a background color is specified. If no operation fits return NONE.
        Return no explanation, markdown or punctuation other than commas.
        """)
        let request = ColorFormat.hexString(color) + "\n" + String(prompt.prefix(400))
        guard let response = try? await session.respond(to: request), !Task.isCancelled else { return nil }
        return validated(response.content)
        #else
        return nil
        #endif
    }

    static func validated(_ answer: String) -> String? {
        let allowed: Set<String> = ["softer", "darker", "brighter", "vivid", "warmer", "cooler",
                                    "white background", "black background", "body text", "aa", "aaa"]
        let words = answer.lowercased().components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard words.allSatisfy(allowed.contains) else { return nil }
        let choices = Set(words)
        for pair in [["softer", "vivid"], ["darker", "brighter"], ["warmer", "cooler"],
                     ["white background", "black background"], ["aa", "aaa"]] where choices.isSuperset(of: pair) {
            return nil
        }
        return words.joined(separator: ", ")
    }
}

/// Save the inputs and explicit role overrides, so restored palettes remain editable.
struct StudioBoard: Identifiable, Codable {
    let id: UUID
    let name: String
    let hex: String
    let styleID: String?
    let mode: String
    let anchor: String
    let overrides: [String: String]
    let locks: [String]?

    @MainActor
    init(name: String, model: PanelModel, locks: [String]? = nil) {
        self.locks = locks
        id = UUID()
        self.name = name
        hex = model.pickHex
        styleID = model.source == .preset ? model.style.id : nil
        mode = model.mode.rawValue
        anchor = model.deriveAnchor.rawValue
        overrides = model.fills.mapValues(ColorFormat.hexString)
    }

    @MainActor
    func restore(_ model: PanelModel) {
        guard let color = ColorFormat.parseHex(hex) else { return }
        model.restoreAll()
        if let style = PaletteEngine.Style.all.first(where: { $0.id == styleID }) {
            model.changeSource(.preset)
            model.changeStyle(style)
        } else {
            model.changeSource(.derive)
        }
        model.mode = PaletteEngine.Mode(rawValue: mode) ?? .light
        model.pick = color
        model.deriveAnchor = PaletteEngine.RoleKey(rawValue: anchor) ?? .primary
        model.fills = overrides.compactMapValues(ColorFormat.parseHex)
    }
}

/// Image swatches arrive in population order; desktop swatches arrive left to right.
struct StudioSeed {
    typealias RGB = ColorFormat.RGB
    let background: RGB
    let foreground: RGB?
    let accent: RGB?

    init?(_ ordered: [RGB]) {
        guard let first = ordered.first else { return nil }
        background = first
        let alternatives = ordered.dropFirst().filter { $0 != first }
        foreground = alternatives.max { Contrast.ratio($0, first) < Contrast.ratio($1, first) }
        accent = alternatives.filter { ColorFormat.hsv($0).sat >= 0.25 }
            .max { ColorFormat.hsv($0).sat < ColorFormat.hsv($1).sat }
    }

    @MainActor
    func apply(to model: PanelModel) {
        model.changeSource(.derive)
        model.restoreAll()
        model.perspective = .roles
        model.mode = PaletteEngine.isDark(background) ? .dark : .light
        model.pick = accent ?? foreground ?? background
        model.fills[PanelModel.fillKey(model.mode, .bg)] = background
        if let foreground { model.fills[PanelModel.fillKey(model.mode, .text)] = foreground }
    }
}
