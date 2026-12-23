import AppKit
import ImageIO
import UniformTypeIdentifiers
import Vision

struct StudioRaster: Sendable {
    typealias RGB = ColorFormat.RGB

    struct Region: Equatable, Sendable {
        let columns: Range<Int>
        let rows: Range<Int>
    }

    struct Swatch: Identifiable, Sendable {
        let color: RGB
        let share: Double
        var id: RGB { color }
    }

    struct Recolor: Sendable {
        let image: CGImage
        let companion: RGB?
        let matchedPixels: Int
    }

    struct TextContrast: Identifiable, Sendable {
        let id = UUID()
        let frame: CGRect
        let foreground: RGB
        let background: RGB

        var result: Contrast.Result { Contrast.evaluate(fg: foreground, bg: background) }
        var needsReview: Bool { !result.normalAA }
    }

    struct TextAudit: Sendable {
        let recognizedCount: Int
        let estimates: [TextContrast]
    }

    // Four bytes per pixel and additional buffers for the live preview.
    static let maximumPixels = 64_000_000
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let bitmapInfo = CGBitmapInfo.byteOrder32Big.union(
        CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    )
    private static let toleranceSquared = 24 * 24
    private static let falloffSquared = 56 * 56

    let width: Int
    let height: Int
    let image: CGImage
    private let pixels: Data

    init?(_ source: CGImage) {
        let width = source.width
        let height = source.height
        guard width > 0, height > 0, width <= Self.maximumPixels / height else { return nil }

        var pixels = Data(count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: Self.colorSpace, bitmapInfo: Self.bitmapInfo.rawValue
            ) else { return false }

            context.setBlendMode(.copy)
            context.interpolationQuality = .none
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn, let image = Self.makeImage(width: width, height: height, pixels: pixels) else { return nil }
        self.width = width
        self.height = height
        self.image = image
        self.pixels = pixels
    }

    /// Coordinates are normalized against the displayed image, starting at the top left.
    func sample(at point: CGPoint) -> RGB? {
        guard (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
        let x = min(width - 1, Int(point.x * CGFloat(width)))
        let y = min(height - 1, Int(point.y * CGFloat(height)))
        let offset = (y * width + x) * 4
        return pixels.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            let alpha = Int(buffer[offset + 3])
            guard alpha > 0 else { return nil }
            return Self.color(in: buffer, at: offset, alpha: alpha)
        }
    }

    func region(for rect: CGRect) -> Region? {
        let clipped = rect.standardized.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !clipped.isEmpty else { return nil }
        let left = Int((clipped.minX * CGFloat(width)).rounded(.down))
        let right = min(width, Int((clipped.maxX * CGFloat(width)).rounded(.up)))
        let top = Int((clipped.minY * CGFloat(height)).rounded(.down))
        let bottom = min(height, Int((clipped.maxY * CGFloat(height)).rounded(.up)))
        guard left < right, top < bottom else { return nil }
        return Region(columns: left..<right, rows: top..<bottom)
    }

    /// Population and centroids are opacity-weighted. Sampling stays bounded on large images.
    func swatches(in region: Region? = nil, excluding target: RGB? = nil) -> [Swatch] {
        struct Bucket {
            var alpha = 0
            var red = 0
            var green = 0
            var blue = 0

            var color: RGB {
                RGB((red + alpha / 2) / alpha, (green + alpha / 2) / alpha, (blue + alpha / 2) / alpha)
            }

            mutating func include(_ color: RGB, alpha: Int) {
                self.alpha += alpha
                red += color.r * alpha
                green += color.g * alpha
                blue += color.b * alpha
            }
        }

        let region = region ?? Region(columns: 0..<width, rows: 0..<height)
        let columns = Self.samplePositions(in: region.columns)
        let rows = Self.samplePositions(in: region.rows)
        var buckets: [Int: Bucket] = [:]
        var total = 0
        pixels.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            for y in rows {
                for x in columns {
                    let offset = (y * width + x) * 4
                    let alpha = Int(buffer[offset + 3])
                    guard alpha > 0 else { continue }
                    let color = Self.color(in: buffer, at: offset, alpha: alpha)
                    if let target, Self.distanceSquared(color, target) < Self.falloffSquared { continue }

                    let key = (color.r >> 4) * 256 + (color.g >> 4) * 16 + (color.b >> 4)
                    buckets[key, default: Bucket()].include(color, alpha: alpha)
                    total += alpha
                }
            }
        }

        let sorted = buckets.sorted {
            if $0.value.alpha == $1.value.alpha { return $0.key < $1.key }
            return $0.value.alpha > $1.value.alpha
        }
        return sorted.prefix(6).map { Swatch(color: $0.value.color, share: Double($0.value.alpha) / Double(total)) }
    }

    /// Vision boxes use a bottom-left origin. The canvas and pixel buffer both use top-left.
    func estimatedTextContrast(visionBox: CGRect) -> TextContrast? {
        let frame = CGRect(
            x: visionBox.minX, y: 1 - visionBox.maxY, width: visionBox.width, height: visionBox.height
        ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let textRegion = region(for: frame) else { return nil }

        let padding = min(8, max(1, textRegion.rows.count / 5))
        let skirt = Region(
            columns: max(0, textRegion.columns.lowerBound - padding)..<min(width, textRegion.columns.upperBound + padding),
            rows: max(0, textRegion.rows.lowerBound - padding)..<min(height, textRegion.rows.upperBound + padding)
        )
        let inside = opaqueColorCounts(in: textRegion)
        let outside = opaqueColorCounts(in: skirt, excluding: textRegion)
        let backgroundCounts = outside.isEmpty ? inside : outside
        let backgroundTotal = backgroundCounts.values.reduce(0, +)
        guard let background = backgroundCounts.max(by: { ranksBelow($0, $1) }),
              background.value * 4 >= backgroundTotal
        else { return nil }

        // Require a repeated color that occurs more often inside the recognized text box.
        let insideTotal = inside.values.reduce(0, +)
        let outsideTotal = max(1, outside.values.reduce(0, +))
        let candidates = inside.filter { color, count in
            color != background.key && count >= 2 &&
                Double(count) / Double(insideTotal) - Double(outside[color, default: 0]) / Double(outsideTotal) >= 0.01
        }
        guard let foreground = candidates.max(by: { ranksBelow($0, $1) })?.key else { return nil }
        return TextContrast(frame: frame, foreground: foreground, background: background.key)
    }

    @concurrent
    func auditText() async throws -> TextAudit {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = false
        request.minimumTextHeightFraction = 0.005
        let observations = try await request.perform(on: image)
        var estimates: [TextContrast] = []
        for observation in observations {
            try Task.checkCancellation()
            if let estimate = estimatedTextContrast(visionBox: observation.boundingBox.cgRect) {
                estimates.append(estimate)
            }
        }
        return TextAudit(recognizedCount: observations.count, estimates: estimates)
    }

    private func opaqueColorCounts(in region: Region, excluding excluded: Region? = nil) -> [RGB: Int] {
        let columns = Self.samplePositions(in: region.columns)
        let rows = Self.samplePositions(in: region.rows)
        var counts: [RGB: Int] = [:]
        pixels.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            for y in rows {
                for x in columns {
                    if let excluded, excluded.rows.contains(y), excluded.columns.contains(x) { continue }
                    let offset = (y * width + x) * 4
                    guard buffer[offset + 3] == 255 else { continue }
                    counts[Self.color(in: buffer, at: offset, alpha: 255), default: 0] += 1
                }
            }
        }
        return counts
    }

    private func ranksBelow(_ left: (key: RGB, value: Int), _ right: (key: RGB, value: Int)) -> Bool {
        if left.value != right.value { return left.value < right.value }
        return (left.key.r, left.key.g, left.key.b) < (right.key.r, right.key.g, right.key.b)
    }

    @concurrent
    func recolor(region: Region, target: RGB, replacement: RGB) async -> Recolor? {
        guard !Task.isCancelled else { return nil }
        let companion = swatches(in: region, excluding: target).first?.color
        var adjusted = pixels
        var matchedPixels = 0
        let finished = adjusted.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            let original = UnsafeRawBufferPointer(buffer)
            for y in region.rows {
                guard !Task.isCancelled else { return false }
                for x in region.columns {
                    let offset = (y * width + x) * 4
                    let alpha = Int(buffer[offset + 3])
                    guard alpha > 0 else { continue }
                    let color = Self.color(in: original, at: offset, alpha: alpha)
                    let distance = Self.distanceSquared(color, target)
                    guard distance < Self.falloffSquared else { continue }

                    // Only a close match starts a replacement. Feather nearby tones to avoid hard edges in gradients.
                    let weight: Double
                    if distance <= Self.toleranceSquared {
                        matchedPixels += 1
                        weight = 1
                    } else {
                        let t = Double(Self.falloffSquared - distance) / Double(Self.falloffSquared - Self.toleranceSquared)
                        weight = t * t * (3 - 2 * t)
                    }
                    let adjusted = RGB(
                        color.r + Int((weight * Double(replacement.r - target.r)).rounded()),
                        color.g + Int((weight * Double(replacement.g - target.g)).rounded()),
                        color.b + Int((weight * Double(replacement.b - target.b)).rounded())
                    )
                    buffer[offset] = Self.premultiply(adjusted.r, alpha: alpha)
                    buffer[offset + 1] = Self.premultiply(adjusted.g, alpha: alpha)
                    buffer[offset + 2] = Self.premultiply(adjusted.b, alpha: alpha)
                }
            }
            return true
        }
        guard finished else { return nil }
        if matchedPixels == 0 || target == replacement {
            return Recolor(image: image, companion: companion, matchedPixels: matchedPixels)
        }
        guard let preview = Self.makeImage(width: width, height: height, pixels: adjusted) else { return nil }
        return Recolor(image: preview, companion: companion, matchedPixels: matchedPixels)
    }

    private static func samplePositions(in bounds: Range<Int>) -> [Int] {
        let count = min(128, bounds.count)
        return (0..<count).map { index in
            bounds.lowerBound + ((2 * index + 1) * bounds.count) / (2 * count)
        }
    }

    private static func distanceSquared(_ color: RGB, _ target: RGB) -> Int {
        let dr = color.r - target.r
        let dg = color.g - target.g
        let db = color.b - target.b
        return dr * dr + dg * dg + db * db
    }

    private static func color(in buffer: UnsafeRawBufferPointer, at offset: Int, alpha: Int) -> RGB {
        if alpha == 255 {
            return RGB(Int(buffer[offset]), Int(buffer[offset + 1]), Int(buffer[offset + 2]))
        }
        return RGB(
            (Int(buffer[offset]) * 255 + alpha / 2) / alpha,
            (Int(buffer[offset + 1]) * 255 + alpha / 2) / alpha,
            (Int(buffer[offset + 2]) * 255 + alpha / 2) / alpha
        )
    }

    private static func premultiply(_ channel: Int, alpha: Int) -> UInt8 {
        UInt8((channel * alpha + 127) / 255)
    }

    private static func makeImage(width: Int, height: Int, pixels: Data) -> CGImage? {
        guard let provider = CGDataProvider(data: pixels as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: width * 4, space: colorSpace, bitmapInfo: bitmapInfo,
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

struct StudioImageDocument: Sendable {
    enum Source: Sendable {
        case bitmap(CGImage)
        case file(URL)
        case data(Data)
    }

    let id = UUID()
    let name: String
    let sourceURL: URL?
    let raster: StudioRaster
    let swatches: [StudioRaster.Swatch]

    @concurrent
    static func read(_ source: Source, name: String) async -> StudioImageDocument? {
        guard !Task.isCancelled else { return nil }
        let image: CGImage?
        let sourceURL: URL?
        switch source {
        case .bitmap(let bitmap):
            image = bitmap
            sourceURL = nil
        case .file(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            image = decode(source)
            sourceURL = url
        case .data(let data):
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            image = decode(source)
            sourceURL = nil
        }
        guard let image, let raster = StudioRaster(image), !Task.isCancelled else { return nil }
        return StudioImageDocument(name: name, sourceURL: sourceURL, raster: raster, swatches: raster.swatches())
    }

    private static func decode(_ image: CGImageSource) -> CGImage? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= StudioRaster.maximumPixels / height
        else { return nil }

        // Decode at the original pixel size, applying camera orientation to both display and sampling.
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        if orientation == 1 {
            return CGImageSourceCreateImageAtIndex(image, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        }
        return CGImageSourceCreateThumbnailAtIndex(image, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
    }

    @concurrent
    static func savePNG(_ image: CGImage, to url: URL) async throws {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        try (data as Data).write(to: url, options: .atomic)
    }
}

@MainActor
final class StudioImage: ObservableObject {
    struct Edit {
        enum Mode {
            case sample
            case recolor
            case textAudit
        }

        var mode = Mode.sample
        var showOriginal = false
        var sampledPoint: CGPoint?
        var target: ColorFormat.RGB?
        var selection: CGRect?
    }

    @Published var edit = Edit()
    @Published private(set) var document: StudioImageDocument?
    @Published private(set) var loading = false
    @Published private(set) var loadFailed = false
    @Published var onOverlay: ((NSImage?) -> Void)?
    var auditOnLoad = false

    private var request = UUID()
    private var loadTask: Task<Void, Never>?

    func load(_ image: NSImage, name: String = studioText("图像", "Image")) {
        let request = beginLoad()
        guard let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            finish(nil, request: request)
            return
        }
        load(.bitmap(bitmap), name: name, request: request)
    }

    func load(_ url: URL) {
        load(.file(url), name: url.lastPathComponent, request: beginLoad())
    }

    func load(_ provider: NSItemProvider) -> Bool {
        let fileType = UTType.fileURL.identifier
        let identifier = provider.hasItemConformingToTypeIdentifier(fileType) ? fileType :
            provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) == true }
        guard let identifier else { return false }

        let request = beginLoad()
        provider.loadDataRepresentation(forTypeIdentifier: identifier) { [weak self] data, _ in
            Task { @MainActor in
                guard let self, self.request == request else { return }
                guard let data else {
                    self.finish(nil, request: request)
                    return
                }
                if identifier == fileType {
                    guard let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL else {
                        self.finish(nil, request: request)
                        return
                    }
                    self.load(.file(url), name: url.lastPathComponent, request: request)
                } else {
                    self.load(.data(data), name: studioText("图像", "Image"), request: request)
                }
            }
        }
        return true
    }

    func restore(_ previous: StudioImageDocument) {
        guard document?.id != previous.id else { return }
        let token = beginLoad()
        finish(previous, request: token)
    }

    private func beginLoad() -> UUID {
        loadTask?.cancel()
        auditOnLoad = false
        onOverlay?(nil)
        onOverlay = nil
        loading = true
        loadFailed = false
        request = UUID()
        return request
    }

    private func load(_ source: StudioImageDocument.Source, name: String, request: UUID) {
        loadTask = Task { [weak self] in
            let result = await StudioImageDocument.read(source, name: name)
            guard !Task.isCancelled else { return }
            self?.finish(result, request: request)
        }
    }

    private func finish(_ result: StudioImageDocument?, request: UUID) {
        guard request == self.request else { return }
        if let result {
            var draft = Edit()
            if auditOnLoad { draft.mode = .textAudit }
            edit = draft
            document = result
        }
        auditOnLoad = false
        loading = false
        loadFailed = result == nil
        loadTask = nil
    }
}
