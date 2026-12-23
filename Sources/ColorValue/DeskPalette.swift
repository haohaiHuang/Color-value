import AppKit
import SwiftUI

enum DeskAsset {
    static func url(_ name: String) -> URL {
        Bundle.main.url(forResource: name, withExtension: "png") ??
            URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Resources/\(name).png")
    }
}

struct DeskPick: Equatable, Sendable {
    var color: ColorFormat.RGB
    var point: CGPoint?

    static func sample(_ raster: StudioRaster, at point: CGPoint) -> DeskPick? {
        raster.sample(at: point).map { DeskPick(color: $0, point: point) }
    }
}

struct DeskPalette: Equatable, Sendable {
    typealias RGB = ColorFormat.RGB
    static let keys = ["background", "surface", "primary", "secondary", "text"]
    static let roles: [PaletteEngine.RoleKey] = [
        .bg, .surface, .primary, .accent, .text, .border, .secondary, .text2, .onPrimary, .success, .warning, .danger
    ]

    static func role(_ index: Int) -> String {
        let role = roles[index]
        return L10n.role(PaletteEngine.roleMeta[role]?.name ?? role.rawValue)
    }

    // Freeze all roles when a scheme is generated. Selecting another object or
    // editing a single swatch must never cause the other colors to be derived again.
    private(set) var scheme: PaletteEngine.Scheme
    private var points = [CGPoint?](repeating: nil, count: roles.count)

    init(scheme: PaletteEngine.Scheme) { self.scheme = scheme }

    init(picks: [DeskPick]) {
        let mode: PaletteEngine.Mode = PaletteEngine.isDark(picks[0].color) ? .dark : .light
        scheme = PaletteEngine.deriveScheme(picks[2].color, mode)
        for (index, pick) in picks.enumerated() { replace(index, with: pick) }
    }

    var picks: [DeskPick] { Self.keys.indices.map { DeskPick(color: self[$0], point: points[$0]) } }
    subscript(index: Int) -> RGB { scheme[Self.roles[index]] }

    mutating func replace(_ index: Int, with pick: DeskPick) {
        scheme[Self.roles[index]] = pick.color
        points[index] = pick.point
    }

    var css: String {
        let lines = picks.enumerated().map { "  --\(Self.keys[$0.offset]): \(ColorFormat.hexString($0.element.color));" }
        return ":root {\n" + lines.joined(separator: "\n") + "\n}"
    }

    var hex: String { picks.map { ColorFormat.hexString($0.color) }.joined(separator: "\n") }

    static func ink(_ color: RGB) -> Color {
        Contrast.relativeLuminance(color) > 0.179 ? .black : .white
    }

    // Art-directed starting positions for the bundled photo. These are sample
    // locations, not preset values. Re-extract and all imports use clustering.
    static func example(_ raster: StudioRaster) -> DeskPalette? {
        let points = [CGPoint(x: 0.399073, y: 0.217023), CGPoint(x: 0.337732, y: 0.582442),
                      CGPoint(x: 0.71, y: 0.505), CGPoint(x: 0.07097, y: 0.75),
                      CGPoint(x: 0.24857, y: 0.45945)]
        let picks = points.compactMap { DeskPick.sample(raster, at: $0) }
        return picks.count == 5 ? DeskPalette(picks: picks) : nil
    }

    // Choose real pixels rather than bucket averages, so sampling a marker always
    // reproduces its value. Bounded sampling keeps the cost independent of file size.
    static func extract(_ raster: StudioRaster, variation: Int = 0) -> DeskPalette? {
        let w = min(82, raster.width), h = min(82, raster.height)
        var samples = [DeskPick]()
        for y in 0..<h {
            for x in 0..<w {
                let offset = Double(variation % 7) / 10
                let p = CGPoint(x: (Double(x) + 0.2 + offset) / Double(w),
                                y: (Double(y) + 0.8 - offset) / Double(h))
                if let pick = DeskPick.sample(raster, at: p) { samples.append(pick) }
            }
        }
        guard !samples.isEmpty else { return nil }
        func distance(_ lhs: RGB, _ rhs: RGB) -> Int {
            let r = lhs.r - rhs.r, g = lhs.g - rhs.g, b = lhs.b - rhs.b
            return 2 * r * r + 4 * g * g + 3 * b * b
        }
        func light(_ c: RGB) -> Int { c.r * 3 + c.g * 6 + c.b }
        let sorted = samples.sorted { light($0.color) < light($1.color) }
        var centers = [sorted[samples.count / 25].color, sorted[samples.count * 24 / 25].color]
        // Account for coverage as well as color distance. A few saturated
        // pixels in a photo or a thin slider in a screenshot shouldn't dominate.
        func bucket(_ c: RGB) -> Int { (c.r >> 5) * 64 + (c.g >> 5) * 8 + (c.b >> 5) }
        var weights = Array(repeating: 0, count: 512)
        for pick in samples { weights[bucket(pick.color)] += 1 }
        // Isolated buckets (e.g. an antialiased edge or a color wheel) are
        // poor foundation colors. Keep small palettes and sparse photos intact.
        let floor = max(1, samples.count / 125)
        let supported = samples.filter { weights[bucket($0.color)] >= floor }
        if weights.filter({ $0 >= floor }).count >= 5 && supported.count * 4 >= samples.count * 3 {
            samples = supported
        }
        while centers.count < 5 {
            var farthest = samples[0].color, largest = -1.0
            for pick in samples {
                var nearest = Int.max
                for center in centers { nearest = min(nearest, distance(center, pick.color)) }
                let score = Double(nearest) * sqrt(Double(weights[bucket(pick.color)]))
                if score > largest { farthest = pick.color; largest = score }
            }
            centers.append(farthest)
        }
        for _ in 0..<6 {
            var sums = Array(repeating: (r: 0, g: 0, b: 0, n: 0), count: 5)
            for sample in samples {
                let c = sample.color
                let i = centers.indices.min { distance(c, centers[$0]) < distance(c, centers[$1]) }!
                sums[i].r += c.r
                sums[i].g += c.g
                sums[i].b += c.b
                sums[i].n += 1
            }
            for (i, sum) in sums.enumerated() where sum.n > 0 {
                centers[i] = RGB(sum.r / sum.n, sum.g / sum.n, sum.b / sum.n)
            }
        }
        centers.sort { light($0) > light($1) }
        func prominence(_ i: Int) -> Double {
            let contrast = min(Contrast.ratio(centers[i], centers[0]), 4.5)
            let coverage = sqrt(Double(weights[bucket(centers[i])] + 1))
            return (ColorFormat.oklch(centers[i]).c + 0.01) * contrast * coverage
        }
        let accent = (1...3).max { prominence($0) < prominence($1) }!
        centers.insert(centers.remove(at: accent), at: 2)
        var picks = [DeskPick]()
        for center in centers {
            var best = samples[0], score = Double.infinity
            for pick in samples {
                let p = pick.point!
                let edge = min(p.x, 1 - p.x, p.y, 1 - p.y)
                let crowd = picks.contains { hypot($0.point!.x - p.x, $0.point!.y - p.y) < 0.14 }
                let value = Double(distance(pick.color, center)) + (edge < 0.045 ? 450 : 0) + (crowd ? 800 : 0)
                if value < score { best = pick; score = value }
            }
            picks.append(best)
        }
        return DeskPalette(picks: picks)
    }
}

@MainActor
final class DeskSession: ObservableObject {
    typealias RGB = ColorFormat.RGB
    struct Board {
        var document: StudioImageDocument
        var samples: DeskPalette
        var palette: DeskPalette
        var alternate: DeskPalette
        var mode: PaletteEngine.Mode
        var locks: Set<String> = []
        var variation = 0

        func colors(_ appearance: PaletteEngine.Mode) -> DeskPalette {
            mode == appearance ? palette : alternate
        }

        @MainActor func output() -> PanelModel {
            let result = PanelModel()
            result.pick = palette[2]
            result.mode = mode
            var values = [String: RGB]()
            for appearance in PaletteEngine.Mode.allCases {
                let scheme = colors(appearance).scheme
                for role in DeskPalette.roles {
                    values[PanelModel.fillKey(appearance, role)] = scheme[role]
                }
            }
            result.fills = values
            return result
        }

        @MainActor func saved(_ name: String) -> StudioBoard {
            StudioBoard(name: name, model: output(), locks: Array(locks))
        }
    }

    let source = StudioImage()
    @Published private(set) var board: Board?
    @Published var selected = 2 {
        willSet { if newValue != selected { finishDrag() } }
    }
    @Published var template = DeskTemplate.music
    @Published var message: String?
    @Published private(set) var analyzing = false
    private var history = [Board]()
    private var dragging: Board?
    var canUndo: Bool { !history.isEmpty }
    var current: RGB? { board?.palette[selected] }
    var name: String {
        guard let d = board?.document, d.sourceURL != DeskAsset.url("Courtyard") else {
            return studioText("午后", "Afternoon")
        }
        return d.sourceURL?.deletingPathExtension().lastPathComponent ?? d.name
    }

    func openSample() { source.load(DeskAsset.url("Courtyard")) }

    func accept(_ document: StudioImageDocument) async {
        guard board?.document.id != document.id else { return }
        analyzing = true
        defer { analyzing = false }
        let example = document.sourceURL == DeskAsset.url("Courtyard")
        let palette = await Task.detached(priority: .userInitiated) {
            example ? DeskPalette.example(document.raster) : DeskPalette.extract(document.raster)
        }.value
        guard !Task.isCancelled, !source.loading else { return }
        guard let palette else {
            if let board { source.restore(board.document) }
            message = studioText("没有找到可取色的像素，请换一张图片。", "No visible samples. Try another image.")
            return
        }
        install(document, palette: palette)
    }

    // Swapping the reference image is safe even when it is a screenshot to try
    // colors on. Only the initial sample initializes an empty workspace.
    func install(_ document: StudioImageDocument, palette: DeskPalette) {
        history.removeAll()
        dragging = nil
        source.restore(document)
        if var next = board {
            if next.document.raster.width * next.document.raster.height < 12_000_000 { history.append(next) }
            next.document = document
            next.samples = palette
            next.variation = 0
            board = next
        } else {
            let mode: PaletteEngine.Mode = PaletteEngine.isDark(palette[0]) ? .dark : .light
            let alternate = PaletteEngine.deriveScheme(palette[2], mode == .light ? .dark : .light)
            board = Board(document: document, samples: palette, palette: palette,
                          alternate: DeskPalette(scheme: alternate), mode: mode)
        }
    }

    private func remember(_ before: Board) {
        if history.count == 32 { history.removeFirst() }
        history.append(before)
    }

    func beginEditing() {
        if dragging == nil { dragging = board }
    }

    func editColor(_ color: RGB) {
        change(DeskPick(color: color), at: selected)
    }

    func change(_ pick: DeskPick, at index: Int) {
        selected = index
        guard var next = board, next.palette[index] != pick.color else { return }
        if dragging == nil { remember(next) }
        next.palette.replace(index, with: pick)
        board = next
    }

    func sample(_ point: CGPoint, index: Int) {
        guard let board, let pick = DeskPick.sample(board.document.raster, at: point) else { return }
        selected = index
        beginEditing()
        change(pick, at: index)
    }

    func finishDrag() {
        guard let before = dragging else { return }
        dragging = nil
        if let board, before.palette.scheme != board.palette.scheme {
            remember(before)
            self.board = board
        }
    }

    func applyRepair(_ pair: StudioContrastPair) {
        guard var next = board, pair.foreground != next.palette[4] || pair.background != next.palette[0] else { return }
        remember(next)
        if pair.foreground != next.palette[4] { next.palette.replace(4, with: DeskPick(color: pair.foreground)) }
        if pair.background != next.palette[0] { next.palette.replace(0, with: DeskPick(color: pair.background)) }
        board = next
    }

    func switchMode(_ mode: PaletteEngine.Mode) {
        guard var next = board, next.mode != mode else { return }
        remember(next)
        next.mode = mode
        swap(&next.palette, &next.alternate)
        board = next
    }

    func toggleLock(_ index: Int) {
        guard var next = board else { return }
        remember(next)
        let key = PanelModel.fillKey(next.mode, DeskPalette.roles[index])
        if !next.locks.insert(key).inserted { next.locks.remove(key) }
        board = next
    }

    func generate(style: PaletteEngine.Style? = nil) {
        guard let color = current else { return }
        func palette(_ mode: PaletteEngine.Mode) -> DeskPalette {
            let scheme = style.map { PaletteEngine.presetScheme($0, mode) }
                ?? PaletteEngine.deriveScheme(color, mode, anchor: DeskPalette.roles[selected])
            return DeskPalette(scheme: scheme)
        }
        replaceBoth(light: palette(.light), dark: palette(.dark))
    }

    func useImage() {
        guard let samples = board?.samples else { return }
        let dark = PaletteEngine.isDark(samples[0])
        let other = DeskPalette(scheme: PaletteEngine.deriveScheme(samples[2], dark ? .light : .dark))
        replaceBoth(light: dark ? other : samples, dark: dark ? samples : other, mode: dark ? .dark : .light)
    }

    private func replaceBoth(light: DeskPalette, dark: DeskPalette, mode: PaletteEngine.Mode? = nil) {
        guard var next = board else { return }
        func preservingLocks(_ palette: DeskPalette, _ mode: PaletteEngine.Mode) -> DeskPalette {
            var result = palette
            for (index, role) in DeskPalette.roles.enumerated() where next.locks.contains(PanelModel.fillKey(mode, role)) {
                result.replace(index, with: DeskPick(color: next.colors(mode)[index]))
            }
            return result
        }
        let light = preservingLocks(light, .light), dark = preservingLocks(dark, .dark)
        let target = mode ?? next.mode
        guard next.mode != target || next.colors(.light) != light || next.colors(.dark) != dark else { return }
        remember(next)
        next.mode = target
        next.palette = target == .light ? light : dark
        next.alternate = target == .light ? dark : light
        board = next
    }

    func restore(_ saved: StudioBoard) {
        guard var next = board else { return }
        let model = PanelModel()
        saved.restore(model)
        remember(next)
        next.mode = model.mode
        next.palette = DeskPalette(scheme: model.currentScheme)
        next.alternate = DeskPalette(scheme: model.scheme(model.mode == .light ? .dark : .light))
        next.locks = Set(saved.locks ?? (saved.styleID == nil ? Array(saved.overrides.keys) : []))
        board = next
    }

    func useCards(_ seed: StudioSeed) {
        let model = PanelModel()
        seed.apply(to: model)
        replaceBoth(light: DeskPalette(scheme: model.scheme(.light)), dark: DeskPalette(scheme: model.scheme(.dark)), mode: model.mode)
    }

    func refresh() async {
        guard let before = board, !analyzing else { return }
        analyzing = true
        defer { analyzing = false }
        let image = before.document.raster, variation = before.variation + 1
        let updated = await Task.detached(priority: .userInitiated) {
            DeskPalette.extract(image, variation: variation)
        }.value
        guard !Task.isCancelled, var next = board, next.document.id == before.document.id, let updated else { return }
        next.samples = updated
        next.variation = variation
        board = next
    }

    func undo() {
        finishDrag()
        guard let last = history.popLast() else { return }
        source.restore(last.document)
        board = last
    }
}
