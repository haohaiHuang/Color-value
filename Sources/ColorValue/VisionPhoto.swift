import Foundation
import ImageIO
import JavaScriptCore
import Vision
import UniformTypeIdentifiers

struct NeedsModel: Error {}

struct PhotoError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Sample: Identifiable {
    let id: String
    let title: String
    let point: CGPoint

    static let all = [
        Sample(id: "2500073", title: "针织毛衣", point: CGPoint(x: 0.594, y: 0.54)),
        Sample(id: "1866149", title: "午后沙发", point: CGPoint(x: 0.58, y: 0.66)),
        Sample(id: "298863", title: "皮革鞋履", point: CGPoint(x: 0.69, y: 0.66)),
        Sample(id: "36464744", title: "沿河街景", point: CGPoint(x: 0.84, y: 0.28))
    ]
}

struct Photo {
    let image: CGImage
    let pixels: Data
    var width: Int { image.width }
    var height: Int { image.height }

    init(url: URL) throws {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600
        ]
        guard let input = CGImageSourceCreateWithURL(url as CFURL, nil),
              let source = CGImageSourceCreateThumbnailAtIndex(input, 0, options as CFDictionary),
              let context = CGContext(data: nil, width: source.width, height: source.height,
                                      bitsPerComponent: 8, bytesPerRow: source.width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let address = context.data else { throw PhotoError("无法读取这张照片，请换一张图片。") }
        context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
        var rgba = Data(bytes: address, count: source.width * source.height * 4)
        // Region.apply expects straight RGB, including along translucent edges.
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let alpha = Int(rgba[i+3])
            if alpha > 0 && alpha < 255 {
                for c in i..<(i+3) {
                    rgba[c] = UInt8(clamping: (Int(rgba[c]) * 255 + alpha / 2) / alpha)
                }
            }
        }
        try self.init(pixels: rgba, width: source.width, height: source.height)
    }

    init(pixels: Data, width: Int, height: Int) throws {
        guard pixels.count == width * height * 4, let provider = CGDataProvider(data: pixels as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent) else { throw PhotoError("无法生成试色图。") }
        self.pixels = pixels
        self.image = image
    }

    func save(to url: URL) throws {
        let data = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw PhotoError("无法创建 PNG。") }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else { throw PhotoError("无法导出试色结果。") }
        try (data as Data).write(to: url, options: .atomic)
    }

    func pixel(_ point: CGPoint) -> Int {
        let x = min(width - 1, max(0, Int(point.x * CGFloat(width))))
        let y = min(height - 1, max(0, Int(point.y * CGFloat(height))))
        return y * width + x
    }

    private func seed(_ point: CGPoint) -> NormalizedPoint {
        let index = pixel(point)
        return NormalizedPoint(x: (Double(index % width) + 0.5) / Double(width),
                               y: 1 - (Double(index / width) + 0.5) / Double(height))
    }

    struct Mask {
        enum Source: String { case vision = "ready", local, similar }
        let bytes: Data
        let protectedSurface: Bool
        var source: Source = .vision
        var omitted: [Int] = []
    }

    @available(macOS 27.0, *)
    func segment(at point: CGPoint, excluding: [CGPoint] = [], download: Bool = false) async throws -> Mask {
        let index = pixel(point)
        guard pixels[index*4+3] > 0 else { throw PhotoError("这里是透明区域，请点在物体上。") }
        let request = GenerateIterativeSegmentationRequest(seedPoint: seed(point))
        if await request.assetStatus != .ready {
            guard download else { throw NeedsModel() }
            do { try await request.downloadAssets() }
            catch { throw PhotoError("模型下载未完成，请检查网络后重新点选物体。") }
            guard await request.assetStatus == .ready else { throw PhotoError("系统模型仍未就绪，请稍后重试。") }
        }
        try Task.checkCancellation()
        for excluded in excluding { try request.addExcludedPoint(seed(excluded)) }
        guard let result = try await request.perform(on: image) else { throw PhotoError("请换个位置点选。") }
        var mask = try result.pixelBuffer.withUnsafeBuffer { try Self.readMask($0) }
        let x = (2 * (index % width) + 1) * 128 / width
        let y = (2 * (index / width) + 1) * 128 / height
        guard mask[y * 256 + x] >= 128 else {
            throw PhotoError("选区未覆盖落点，请点在物体内部。")
        }
        let initial = Mask(bytes: mask, protectedSurface: false)
        let islands = enclosedObjects(in: mask, seed: y * 256 + x)
        guard !islands.isEmpty, excluding.count < 10 else { return initial }
        try Task.checkCancellation()
        let refined = GenerateIterativeSegmentationRequest(seedPoint: seed(point))
        // Reserve the available prompts for manual exclusions first.
        for p in (excluding + islands).prefix(10) { try refined.addExcludedPoint(seed(p)) }
        guard let observation = try await refined.perform(on: image) else { return initial }
        let second = try observation.pixelBuffer.withUnsafeBuffer { try Self.readMask($0) }
        // Reject a change of subject when refining a surface.
        let overlap = mask.indices.filter { mask[$0] >= 128 && second[$0] >= 128 }.count
        guard second[y * 256 + x] >= 128, overlap * 2 > mask.filter({ $0 >= 128 }).count else { return initial }
        for i in mask.indices { mask[i] = min(mask[i], second[i]) }
        return Mask(bytes: mask, protectedSurface: true)
    }

    // A broad, uniform surface may be grouped with objects resting on it.
    // Use enclosed patches as negative prompts, leaving the outline to Vision.
    private func enclosedObjects(in mask: Data, seed: Int) -> [CGPoint] {
        let size = mask.filter { $0 >= 128 }.count
        guard size > mask.count / 8,
              let context = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8,
                                      bytesPerRow: 1024, space: image.colorSpace!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let address = context.data else { return [] }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: 256, height: 256))
        let rgb = address.assumingMemoryBound(to: UInt8.self)
        func channel(_ p: Int, _ c: Int) -> Int { Int(rgb[p * 4 + c]) - Int(rgb[seed * 4 + c]) }
        var candidate = [Bool](repeating: false, count: mask.count)
        var count = 0
        for p in mask.indices where mask[p] >= 128 {
            let g = channel(p, 1)
            let a = channel(p, 0) - g, b = channel(p, 2) - g
            if abs(g) > 65 || a*a + b*b > 144 {
                candidate[p] = true
                count += 1
            }
        }
        guard count < size * 2 / 5 else { return [] }
        var hints: [(size: Int, point: CGPoint)] = []
        for start in mask.indices where candidate[start] {
            var queue = [start], head = 0
            var edge = false, sumX = 0, sumY = 0
            candidate[start] = false
            while head < queue.count {
                let p = queue[head]
                head += 1
                sumX += p % 256
                sumY += p / 256
                if p % 256 == 0 || p % 256 == 255 || p < 256 || p >= 255 * 256 {
                    edge = true
                    continue
                }
                for q in [p-1, p+1, p-256, p+256] {
                    if mask[q] < 128 { edge = true }
                    if candidate[q] {
                        candidate[q] = false
                        queue.append(q)
                    }
                }
            }
            guard !edge, queue.count >= 32, queue.count < size / 10 else { continue }
            let x = sumX / queue.count, y = sumY / queue.count
            guard queue.contains(y * 256 + x) else { continue }
            hints.append((queue.count, CGPoint(x: (Double(x)+0.5)/256, y: (Double(y)+0.5)/256)))
        }
        guard hints.count >= 2 else { return [] }
        return hints.sorted { $0.size > $1.size }.map(\.point)
    }

    // Match the 256 x 256, top-down samples used by bench/vision.swift.
    private static func readMask(_ buffer: CVPixelBuffer) throws -> Data {
        guard CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else {
            throw PhotoError("无法读取 Vision 选区。")
        }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { throw PhotoError("选区为空。") }
        let format = CVPixelBufferGetPixelFormatType(buffer)
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        var bytes = Data(capacity: 65536)
        for y in 0..<256 {
            let row = base.advanced(by: ((2*y+1)*h/512) * CVPixelBufferGetBytesPerRow(buffer))
            for x in 0..<256 {
                let u = (2*x+1)*w/512
                let value: Float
                switch format {
                case kCVPixelFormatType_OneComponent8:
                    bytes.append(row.load(fromByteOffset: u, as: UInt8.self))
                    continue
                case kCVPixelFormatType_OneComponent16Half:
                    value = Float(row.load(fromByteOffset: u*2, as: Float16.self))
                case kCVPixelFormatType_OneComponent32Float:
                    value = row.load(fromByteOffset: u*4, as: Float.self)
                default: throw PhotoError("暂不支持此 Vision 选区格式。")
                }
                bytes.append(value.isFinite ? UInt8((min(1, max(0, value)) * 255).rounded()) : 0)
            }
        }
        return bytes
    }
}

struct Preview {
    let photo: Photo
    let overlay: CGImage
    let mask: Data
}

// Share masks across undo snapshots. A stored edit does not retain a photo
// or a JavaScript context, and can be replayed without running Vision.
struct Tint {
    let point: CGPoint
    let vision: Photo.Mask
    let exclusions: [CGPoint]
    let amount: Int
    let color: Int
    let mask: Data
}

// One isolated JavaScriptCore context per point. Slider changes reuse Vision's mask.
actor Selection {
    let point: CGPoint
    let vision: Photo.Mask
    let mode: String
    private let context: JSContext
    private let photo: Photo
    private let overlayBase: Photo

    private static func loadRegion(in js: JSContext, resources: URL) throws {
        let region = try String(contentsOf: resources.appendingPathComponent("region.js"), encoding: .utf8)
        js.evaluateScript(region + """

        function applyTints(out, edits) {
            for (const {point, mask, rgb} of edits) {
                const source = out.slice(4*point, 4*point+3)
                Region.apply(out, out, {source, mask}, rgb)
            }
            return out
        }
        """)
        guard js.exception == nil else { throw PhotoError("无法载入换色算法。") }
    }

    private static func layers(_ edits: ArraySlice<Tint>, photo: Photo, in js: JSContext) throws -> [[String: Any]] {
        try edits.map { edit in
            ["point": photo.pixel(edit.point), "mask": try array(edit.mask, in: js),
             "rgb": [edit.color >> 16, (edit.color >> 8) & 255, edit.color & 255]]
        }
    }

    static func compose(_ original: Photo, edits: ArraySlice<Tint>, resources: URL) async throws -> Photo {
        guard !edits.isEmpty else { return original }
        guard let js = JSContext() else { throw PhotoError("无法初始化试色工具。") }
        try loadRegion(in: js, resources: resources)
        let pixels = try array(original.pixels, in: js)
        let saved = try layers(edits, photo: original, in: js)
        let result = js.objectForKeyedSubscript("applyTints")?.call(withArguments: [pixels, saved])
        guard js.exception == nil else { throw PhotoError("无法重建试色结果。") }
        let data = try bytes(result, count: original.pixels.count, in: js)
        return try Photo(pixels: data, width: original.width, height: original.height)
    }

    init(photo: Photo, point: CGPoint, mask: Photo.Mask, resources: URL,
         saved: Tint? = nil, following: ArraySlice<Tint> = [], overlayBase: Photo? = nil) throws {
        self.photo = photo
        self.overlayBase = overlayBase ?? photo
        self.point = point
        self.vision = mask
        guard let js = JSContext() else { throw PhotoError("无法初始化试色工具。") }
        context = js
        try Self.loadRegion(in: js, resources: resources)
        let hybrid = try String(contentsOf: resources.appendingPathComponent("hybrid.js"), encoding: .utf8)
        let source = """
        function prepare(data, width, height, point, mask, protectedSurface, savedMask, savedAmount, following, mode, omitted) {
            const doc = {image: {data, width, height}}
            const $ = () => null
            \(hybrid)
            function localArea(it) {
                if (it.area?.amount === it.amount) return it.area
                if (!protectedSurface) return Region.inspect(doc.image, it.point, it.amount)
                // Keep the colour affinity gate, without growing similar colours
                // back into objects that the second Vision pass excluded.
                return {mask: new Uint8Array(width*height), source: data.slice(4*point, 4*point+3)}
            }
            const item = {point, smart: true, ai: null, amount: savedAmount}
            if (mode === 'ready') item.ai = {mask}
            if (mode === 'local') {
                // Rank the three SAM candidates once. A missed seed still has a colour selection.
                try {
                    // selectMask ranks candidates against this same 50% colour region.
                    item.area = Region.inspect(doc.image, point, 50)
                    item.ai = selectMask(mask.buffer, doc, item)
                }
                catch { mode = 'similar' }
            }
            function exclude(area) {
                // Preserve each manual exclusion even if a model ignores a negative point.
                for (const p of omitted) {
                    const x = p % width, y = Math.floor(p / width)
                    const radius = Math.max(1, Math.round(Math.min(width, height) * .035))
                    for (let v = Math.max(0, y-radius); v <= Math.min(height-1, y+radius); v++) {
                        for (let u = Math.max(0, x-radius); u <= Math.min(width-1, x+radius); u++) {
                            const q = v*width+u
                            if (q === point || !area.mask[q]) continue
                            const d = Math.hypot(u-x, v-y) / radius
                            if (d < 1) area.mask[q] *= Math.max(0, (d-.75)*4)
                        }
                    }
                }
            }
            let area = savedMask ? {mask: savedMask, source: data.slice(4*point, 4*point+3)} : null
            function render(amount, rgb) {
                if (!area || item.amount !== amount) {
                    item.amount = amount
                    area = hybridArea(item)
                    exclude(area)
                }
                item.area = null
                const out = data.slice()
                Region.apply(out, data, area, rgb)
                return {out: applyTints(out, following), mask: area.mask}
            }
            render.mode = mode
            return render
        }
        """
        js.evaluateScript(source)
        guard js.exception == nil, let prepare = js.objectForKeyedSubscript("prepare"),
              let render = prepare.call(withArguments: [
                try Self.array(photo.pixels, in: js), photo.width, photo.height,
                photo.pixel(point), mask.bytes.isEmpty ? JSValue(nullIn: js)! : try Self.array(mask.bytes, in: js),
                mask.protectedSurface,
                try saved.map { try Self.array($0.mask, in: js) } ?? JSValue(nullIn: js)!,
                saved?.amount ?? 0, try Self.layers(following, photo: photo, in: js),
                mask.source.rawValue, mask.omitted
              ]), js.exception == nil else { throw PhotoError("无法载入选区算法。") }
        mode = render.forProperty("mode").toString()
        js.setObject(render, forKeyedSubscript: "render" as NSString)
    }

    private static func array(_ data: Data, in js: JSContext) throws -> JSValue {
        guard let array = JSObjectMakeTypedArray(js.jsGlobalContextRef, kJSTypedArrayTypeUint8ClampedArray, data.count, nil),
              let buffer = JSObjectGetTypedArrayBytesPtr(js.jsGlobalContextRef, array, nil) else {
            throw PhotoError("无法载入图像数据。")
        }
        data.copyBytes(to: buffer.assumingMemoryBound(to: UInt8.self), count: data.count)
        return JSValue(jsValueRef: array, in: js)
    }

    private static func bytes(_ value: JSValue?, count: Int, in context: JSContext) throws -> Data {
        guard let value, value.isObject, let object = value.jsValueRef,
              JSObjectGetTypedArrayByteLength(context.jsGlobalContextRef, object, nil) == count,
              let address = JSObjectGetTypedArrayBytesPtr(context.jsGlobalContextRef, object, nil)
        else { throw PhotoError("无法生成选区数据。") }
        return Data(bytes: address, count: count)
    }

    func render(amount: Int, color: Int) throws -> Preview {
        try Task.checkCancellation()
        let rgb = [color >> 16, (color >> 8) & 255, color & 255]
        guard let result = context.objectForKeyedSubscript("render")?.call(withArguments: [amount, rgb]),
              context.exception == nil else { throw PhotoError("试色失败，请重新点选。") }
        let mask = try Self.bytes(result.forProperty("mask"), count: photo.width * photo.height, in: context)
        let out = try Self.bytes(result.forProperty("out"), count: photo.pixels.count, in: context)
        let changed = try Photo(pixels: out, width: photo.width, height: photo.height)
        // Revisiting an older tint must keep later colours visible behind the overlay.
        var overlay = overlayBase.pixels
        overlay.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            for p in mask.indices where mask[p] > 0 {
                let t = Int(mask[p]) * 3 / 4
                for (channel, tint) in [0, 232, 222].enumerated() {
                    let i = 4*p + channel
                    raw[i] = UInt8((Int(raw[i]) * (255-t) + tint*t) / 255)
                }
            }
        }
        let marked = try Photo(pixels: overlay, width: photo.width, height: photo.height)
        return Preview(photo: changed, overlay: marked.image, mask: mask)
    }
}
