import Foundation

// The helper receives only pixels and points. It never needs the user's file URL.
actor LocalPhoto {
    let helper: URL
    let models: URL

    init(resources: URL) {
        helper = resources.deletingLastPathComponent().appendingPathComponent("Helpers/StudioSegmenter")
        models = resources.appendingPathComponent("SAM")
    }

    nonisolated var available: Bool {
        FileManager.default.isExecutableFile(atPath: helper.path) &&
        ["vision_encoder", "prompt_encoder_mask_decoder"].allSatisfy { name in
            [".onnx", ".onnx_data"].allSatisfy {
                FileManager.default.isReadableFile(atPath: models.appendingPathComponent(name + $0).path)
            }
        }
    }

    private var cached: (worker: Worker, width: Int, pixels: Data, points: [Int], packet: Data)?
    private var expiry: Task<Void, Never>?
    private var generation = 0

    private func expire() {
        if !Task.isCancelled { cached = nil }
    }

    func predict(_ photo: Photo, points: [Int]) async throws -> Data? {
        try Task.checkCancellation()
        guard available, (1...11).contains(points.count),
              points.allSatisfy({ (0..<(photo.width * photo.height)).contains($0) }) else { return nil }

        // One photo per editor. Equal dimensions alone are insufficient after recoloring.
        generation &+= 1
        let request = generation
        expiry?.cancel()
        if cached?.width != photo.width || cached?.pixels != photo.pixels || cached?.worker.process.isRunning != true {
            cached = nil
        }
        if cached?.points != points {
            // Take exclusive ownership before suspending. A cancelled request never shares its pipe.
            let existing = cached?.worker
            cached = nil
            let worker = try existing ?? Worker(helper, models, photo.width, photo.height)
            let packet = try await worker.run(existing == nil ? photo.pixels : nil, points)
            try Task.checkCancellation()
            guard request == generation else { return packet }
            cached = (worker, photo.width, photo.pixels, points, packet)
        }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            await self?.expire()
        }
        return cached?.packet
    }

    private final class Worker: Sendable {
        let process = Process()
        let input: FileHandle
        let output: FileHandle

        init(_ helper: URL, _ models: URL, _ width: Int, _ height: Int) throws {
            let stdin = Pipe(), stdout = Pipe()
            input = stdin.fileHandleForWriting
            output = stdout.fileHandleForReading
            process.standardInput = stdin
            process.standardOutput = stdout
            // Keep the encoder's released scratch buffers out of this child's large allocation cache.
            var environment = ProcessInfo.processInfo.environment
            environment["MallocLargeCache"] = "0"
            process.environment = environment
            process.executableURL = helper
            process.arguments = [models.path, String(width), String(height), "--stream"]
            _ = fcntl(input.fileDescriptor, F_SETNOSIGPIPE, 1)
            try process.run()
        }

        deinit {
            try? input.close()
            if process.isRunning { process.terminate() }
        }

        func run(_ pixels: Data?, _ points: [Int]) async throws -> Data {
            let timeout = DispatchWorkItem { [weak process] in
                if let process, process.isRunning { process.terminate() }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: timeout)
            defer { timeout.cancel() }
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    DispatchQueue.global(qos: .userInitiated).async { [self] in
                        continuation.resume(with: Result {
                            if let pixels { try input.write(contentsOf: pixels) }
                            let prompt = ([points.count] + points).map { UInt32($0).littleEndian }
                            try prompt.withUnsafeBytes { try input.write(contentsOf: $0) }
                            // The child stays alive, so read exactly one packet without waiting for EOF.
                            let size = 12 + 3 * 256 * 256
                            var data = Data(capacity: size)
                            while data.count < size {
                                guard let part = try output.read(upToCount: size - data.count), !part.isEmpty else {
                                    throw CocoaError(.fileReadCorruptFile)
                                }
                                data.append(part)
                            }
                            return data
                        })
                    }
                }
            } onCancel: { [process] in
                if process.isRunning { process.terminate() }
            }
        }
    }
}

extension Photo {
    func previewMask(at point: CGPoint, excluding: [CGPoint], download: Bool, local: LocalPhoto) async throws -> Mask {
        if #available(macOS 27.0, *) {
            return try await segment(at: point, excluding: excluding, download: download)
        }
        let seed = pixel(point)
        guard pixels[seed * 4 + 3] > 0 else { throw PhotoError("这里是透明区域，请点在物体上。") }
        let omitted = excluding.map(pixel)
        guard !omitted.contains(seed) else { throw PhotoError("请在选区起点以外的位置排除误选。") }
        let predictions = try? await local.predict(self, points: [seed] + omitted)
        try Task.checkCancellation()
        return Mask(bytes: predictions ?? Data(), protectedSurface: false,
                    source: predictions == nil ? .similar : .local, omitted: omitted)
    }
}
