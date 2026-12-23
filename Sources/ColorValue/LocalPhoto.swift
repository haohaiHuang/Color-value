import Foundation

// The helper receives only pixels and points. It never needs the user's file URL.
struct LocalPhoto {
    let helper: URL
    let models: URL

    init(resources: URL) {
        helper = resources.deletingLastPathComponent().appendingPathComponent("Helpers/StudioSegmenter")
        models = resources.appendingPathComponent("SAM")
    }

    var available: Bool {
        FileManager.default.isExecutableFile(atPath: helper.path) &&
        ["vision_encoder", "prompt_encoder_mask_decoder"].allSatisfy { name in
            [".onnx", ".onnx_data"].allSatisfy {
                FileManager.default.isReadableFile(atPath: models.appendingPathComponent(name + $0).path)
            }
        }
    }

    func predict(_ photo: Photo, points: [Int]) async throws -> Data? {
        guard available else { return nil }
        let process = Process()
        process.executableURL = helper
        process.arguments = [models.path, String(photo.width), String(photo.height)] +
            points.flatMap { [String($0 % photo.width), String($0 / photo.width)] }
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        try Task.checkCancellation()
        try process.run()
        let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: timeout)
        defer { timeout.cancel() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let writer = input.fileHandleForWriting
                    do {
                        // A missing runtime can close stdin before our first write.
                        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
                        try writer.write(contentsOf: photo.pixels)
                        try writer.close()
                        let result = try output.fileHandleForReading.readToEnd()
                        process.waitUntilExit()
                        // Three Float32 scores followed by three 256-square alpha masks.
                        guard process.terminationStatus == 0, result?.count == 12 + 3 * 256 * 256 else {
                            continuation.resume(returning: nil)
                            return
                        }
                        continuation.resume(returning: result)
                    } catch {
                        try? writer.close()
                        if process.isRunning { process.terminate() }
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }
}

extension Photo {
    func previewMask(at point: CGPoint, excluding: [CGPoint], download: Bool, resources: URL) async throws -> Mask {
        if #available(macOS 27.0, *) {
            return try await segment(at: point, excluding: excluding, download: download)
        }
        let seed = pixel(point)
        guard pixels[seed * 4 + 3] > 0 else { throw PhotoError("这里是透明区域，请点在物体上。") }
        let omitted = excluding.map(pixel)
        guard !omitted.contains(seed) else { throw PhotoError("请在选区起点以外的位置排除误选。") }
        let predictions = try? await LocalPhoto(resources: resources).predict(self, points: [seed] + omitted)
        try Task.checkCancellation()
        return Mask(bytes: predictions ?? Data(), protectedSurface: false,
                    source: predictions == nil ? .similar : .local, omitted: omitted)
    }
}
