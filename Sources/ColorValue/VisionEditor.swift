import SwiftUI
import UniformTypeIdentifiers
enum Display {
    case result, mask, original
}

@MainActor @Observable
final class Editor {
    enum Activity { case idle, loading, preparing, locating, rendering, replaying }
    private var activity = Activity.idle
    var busy: Bool { activity != .idle }
    var locating: Bool { busy && activity != .rendering }
    var preparing: Bool { activity == .preparing }
    var replaying: Bool { activity == .replaying }

    let resources: URL
    init(resources: URL = Bundle.main.resourceURL!) {
        self.resources = resources
    }

    var name = ""
    var original: Photo?
    var base: Photo?
    private(set) var edits: [Tint] = []
    private var history: [[Tint]] = []
    private var activeIndex: Int?
    private var startNewUndo = true
    // Only exclusions added since selection or dyeing precede the colour undo.
    private var retainedExclusionCount = 0
    private var queuedTap: CGPoint?
    private var pendingDye = false
    var canUndo: Bool { !busy && (selection != nil || !history.isEmpty) }
    var hasEdits: Bool { !edits.isEmpty }
    var selection: Selection?
    var excluding = false
    var exclusions: [CGPoint] = []
    var preview: Preview?
    var display = Display.result
    var amount = 50.0
    var color = 0x386DA0
    var field = "386DA0"
    var hasColor: Bool { activeIndex != nil }
    var pendingTap: CGPoint?
    var pendingRequest: (point: CGPoint, exclusions: [CGPoint], correcting: Bool)?
    var error: String?
    private var work: Task<Void, Never>?

    var shown: CGImage? {
        switch display {
        case .original: return original?.image
        case .mask: return preview?.overlay ?? base?.image
        case .result: return result?.image
        }
    }

    var result: Photo? { base }
    var canExport: Bool { !busy && hasEdits }

    func load(_ url: URL, title: String) {
        work?.cancel()
        queuedTap = nil
        pendingDye = false
        pendingTap = nil
        activity = .loading
        work = Task {
            do {
                let photo = try await Task.detached { try Photo(url: url) }.value
                try Task.checkCancellation()
                name = title
                original = photo
                base = photo
                edits = []
                history = []
                amount = 50
                clearSelection()
            } catch {
                if !Task.isCancelled {
                    self.error = error.localizedDescription
                    activity = .idle
                }
            }
        }
    }

    func sample(_ item: Sample) {
        load(resources.appendingPathComponent(item.id + ".jpg"), title: item.title)
    }

    func tap(_ point: CGPoint) {
        guard activity != .loading && !preparing && !replaying else { return }
        if activity == .rendering {
            queuedTap = point
            return
        }
        if excluding, let selection {
            guard exclusions.count < 10 else {
                error = "这个选区已添加 10 个排除点，请先撤销一个排除点。"
                return
            }
            pick(selection.point, excluding: exclusions + [point], correcting: true)
        } else {
            pick(point)
        }
    }

    func pick(_ point: CGPoint, excluding corrections: [CGPoint] = [], correcting: Bool = false, download: Bool = false) {
        guard let original, let base else { return }
        work?.cancel()
        excluding = false
        pendingTap = corrections.last ?? point
        activity = download ? .preparing : .locating
        work = Task {
            defer { if !Task.isCancelled { pendingTap = nil } }
            do {
                let pixel = original.pixel(point)
                let index = correcting ? activeIndex : edits.indices.last {
                    edits[$0].mask[pixel] >= 128 || original.pixel(edits[$0].point) == pixel
                }
                let saved = correcting ? nil : index.map { edits[$0] }
                let input: Photo
                if let index {
                    input = try await Selection.compose(original, edits: edits[..<index], resources: resources)
                } else {
                    input = base
                }
                try Task.checkCancellation()
                let mask: Photo.Mask
                if let saved {
                    mask = saved.vision
                } else {
                    mask = try await input.previewMask(at: point, excluding: corrections, download: download, resources: resources)
                }
                try Task.checkCancellation()
                let following = index.map { edits[($0 + 1)...] } ?? []
                let area = try Selection(photo: input, point: saved?.point ?? point, mask: mask,
                                         resources: resources, saved: saved, following: following,
                                         overlayBase: following.isEmpty ? nil : base)
                let range = saved?.amount ?? Int(amount)
                let target = saved?.color ?? color
                let next = try await area.render(amount: range, color: target)
                try Task.checkCancellation()
                selection = area
                activeIndex = index
                exclusions = saved?.exclusions ?? corrections
                if !correcting { retainedExclusionCount = exclusions.count }
                amount = Double(range)
                color = target
                field = String(format: "%06X", color)
                preview = next
                if correcting && hasColor {
                    record(next, for: area)
                } else {
                    startNewUndo = true
                }
                activity = .idle
                display = saved != nil || !hasColor ? .mask : .result
            } catch is NeedsModel {
                if !Task.isCancelled {
                    pendingRequest = (point, corrections, correcting)
                    activity = .idle
                }
            } catch {
                if !Task.isCancelled {
                    self.error = error.localizedDescription
                    activity = .idle
                }
            }
        }
    }

    private func remember() {
        history.append(edits)
        if history.count > 8 { history.removeFirst() }
    }

    private func record(_ rendered: Preview, for area: Selection) {
        if startNewUndo { remember() }
        startNewUndo = false
        let tint = Tint(point: area.point, vision: area.vision, exclusions: exclusions,
                        amount: Int(amount), color: color, mask: rendered.mask)
        if let activeIndex {
            edits[activeIndex] = tint
        } else {
            activeIndex = edits.count
            edits.append(tint)
        }
        base = rendered.photo
    }

    func refresh() {
        guard let selection, !locating else { return }
        work?.cancel()
        activity = .rendering
        work = Task {
            do {
                try await Task.sleep(for: .milliseconds(25))
                let next = try await selection.render(amount: Int(amount), color: color)
                try Task.checkCancellation()
                preview = next
                if pendingDye { retainedExclusionCount = exclusions.count }
                if pendingDye || hasColor { record(next, for: selection) }
                pendingDye = false
                activity = .idle
                if let queuedTap {
                    self.queuedTap = nil
                    tap(queuedTap)
                }
            } catch {
                if !Task.isCancelled { clearSelection(); self.error = error.localizedDescription }
            }
        }
    }

    func dye(_ value: Int) {
        guard selection != nil, !locating else { return }
        color = value
        field = String(format: "%06X", value)
        excluding = false
        display = .result
        pendingDye = true
        refresh()
    }

    func submit() {
        let text = field.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = Int(digits, radix: 16) else {
            field = String(format: "%06X", color)
            error = "请输入六位 HEX 色值，例如 386DA0。"
            return
        }
        dye(value)
    }

    func clearSelection() {
        work?.cancel()
        excluding = false
        exclusions = []
        retainedExclusionCount = 0
        selection = nil
        pendingTap = nil
        activeIndex = nil
        startNewUndo = true
        queuedTap = nil
        pendingDye = false
        preview = nil
        display = .result
        activity = .idle
    }

    func restoreOriginal() {
        guard let activeIndex, !busy else { return }
        var remaining = edits
        remaining.remove(at: activeIndex)
        replaceEdits(remaining, undoing: false)
    }

    private func replaceEdits(_ updated: [Tint], undoing: Bool) {
        guard let original else { return }
        work?.cancel()
        activity = .replaying
        work = Task {
            do {
                let image = try await Selection.compose(original, edits: updated[...], resources: resources)
                try Task.checkCancellation()
                if undoing { history.removeLast() } else { remember() }
                edits = updated
                base = image
                clearSelection()
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription; activity = .idle }
            }
        }
    }

    func undo() {
        guard !busy else { return }
        if let selection, exclusions.count > retainedExclusionCount {
            pick(selection.point, excluding: Array(exclusions.dropLast()), correcting: true)
        } else if selection != nil && startNewUndo {
            clearSelection()
        } else if let last = history.last {
            replaceEdits(last, undoing: true)
        } else {
            clearSelection()
        }
    }

    func openPhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url {
            load(url, title: url.deletingPathExtension().lastPathComponent)
        }
    }

    func export() {
        guard canExport, let result else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = name + "-试色.png"
        if panel.runModal() == .OK, let url = panel.url {
            do { try result.save(to: url) }
            catch { self.error = error.localizedDescription }
        }
    }
}

import ImageIO
import Vision

@MainActor enum StudioHelp {
    static func vision() async -> String {
        guard #available(macOS 27.0, *) else {
            return LocalPhoto(resources: Bundle.main.resourceURL!).available ? "local" : "similar"
        }
        let task = GenerateIterativeSegmentationRequest(seedPoint: NormalizedPoint(x: 0.5, y: 0.5))
        return await task.assetStatus == .ready ? "ready" : "download"
    }
}

// Only the preview's photo page receives this bridge. Pixel processing stays in the tested editor.
extension Editor {
    private func frame(_ image: CGImage) throws -> String {
        let bytes = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw PhotoError("无法创建预览。") }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw PhotoError("无法生成预览。") }
        return "data:image/png;base64," + (bytes as Data).base64EncodedString()
    }

    func performPhotoAction(_ body: [String: Any], window: NSWindow?, english: Bool = false) async throws -> [String: Any] {
        let action = body["op"] as? String
        var temporary: URL?
        defer { if let temporary { try? FileManager.default.removeItem(at: temporary) } }
        error = nil
        if action != "download" { pendingRequest = nil }
        switch action {
        case "sample":
            guard let sample = Sample.all.first(where: { $0.id == body["id"] as? String }) else { throw PhotoError("没有这张样片。") }
            self.sample(sample)
        case "open":
            let panel = NSOpenPanel()
            panel.title = english ? "Open Photo" : "打开照片"
            panel.allowedContentTypes = [.image]
            guard let window, await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return [:] }
            load(url, title: url.deletingPathExtension().lastPathComponent)
        case "drop":
            guard let encoded = body["data"] as? String, let data = Data(base64Encoded: encoded)
            else { throw PhotoError("无法读取图片。") }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try data.write(to: url, options: .atomic)
            temporary = url
            load(url, title: body["name"] as? String ?? "导入的照片")
        case "tap":
            guard let x = body["x"] as? Double, let y = body["y"] as? Double,
                  (0...1).contains(x), (0...1).contains(y) else { return [:] }
            excluding = body["exclude"] as? Bool == true
            tap(CGPoint(x: x, y: y))
        case "download":
            guard let request = pendingRequest else { return [:] }
            pendingRequest = nil
            pick(request.point, excluding: request.exclusions, correcting: request.correcting, download: true)
        case "dye":
            guard let value = body["color"] as? String, let number = Int(value.dropFirst(), radix: 16),
                  value.count == 7, number <= 0xffffff, number >= 0 else { return [:] }
            dye(number)
        case "range":
            guard let n = body["amount"] as? Int, (0...100).contains(n) else { return [:] }
            amount = Double(n)
            refresh()
        case "restore": restoreOriginal()
        case "clear": clearSelection()
        case "undo": undo()
        case "export":
            guard let window, let result, canExport else { return [:] }
            let panel = NSSavePanel()
            panel.title = english ? "Save Recolored Photo" : "保存试色结果"
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = name + "-试色.png"
            if await panel.beginSheetModal(for: window) == .OK, let url = panel.url {
                try result.save(to: url)
                return ["saved": true]
            }
            return [:]
        default: return [:]
        }
        await work?.value
        if let error { throw PhotoError(error) }
        if pendingRequest != nil { return ["download": true] }
        guard let original, let base else { return [:] }
        var info: [String: Any] = [
            "name": name, "width": original.width, "height": original.height,
            "undo": canUndo, "edited": hasColor, "count": edits.count, "amount": Int(amount),
            "originalColor": "", "exclusions": exclusions.map { [$0.x, $0.y] },
            "result": try frame(base.image)
        ]
        if let selection, let preview {
            let point = selection.point
            let i = original.pixel(point) * 4
            info["originalColor"] = String(format: "#%02X%02X%02X", original.pixels[i], original.pixels[i+1], original.pixels[i+2])
            info["selectionMode"] = selection.mode
            info["point"] = [point.x, point.y]
            info["color"] = "#" + field
            info["mask"] = try frame(preview.overlay)
        }
        return info
    }
}
