import Foundation

/// No listening socket. One confirmed screenshot is passed to a short-lived bundled helper.
struct StudioImport: Sendable {
    let executable: URL
    let searchPath: String

    init(bundle: Bundle = .main) {
        executable = bundle.bundleURL.appendingPathComponent("Contents/Helpers/StudioImporter")
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        // Finder doesn't read the user's shell setup. Include common npm, Homebrew and user installs.
        let paths = [ProcessInfo.processInfo.environment["PATH"] ?? "", "\(home)/.npm-global/bin",
                     "\(home)/.local/bin", "\(home)/.volta/bin", "\(home)/.bun/bin",
                     "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        searchPath = paths.joined(separator: ":").split(separator: ":").filter { $0.hasPrefix("/") }.joined(separator: ":")
    }

    var available: [String] {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else { return [] }
        return ["codex", "pi"].filter { name in
            searchPath.split(separator: ":").contains { folder in
                FileManager.default.isExecutableFile(atPath: "\(folder)/\(name)")
            }
        }
    }

    func listModels(_ engine: String) async throws -> [String] {
        try await Task.detached(priority: .userInitiated) {
            try StudioModels.list(engine: engine, path: searchPath)
        }.value
    }

    // Older Pi profiles always ran with --provider deepseek, even for IDs containing a slash.
    static func localProfiles(_ stored: [[String: Any]]) -> [[String: Any]] {
        stored.map { profile in
            var item = profile
            let qualified = item.removeValue(forKey: "providerQualified") as? Bool == true
            if item["id"] as? String == "pi", !qualified, let model = item["model"] as? String {
                item["model"] = "deepseek/" + model
            }
            return item
        }
    }

    static func payload(_ message: [String: String]) throws -> Data {
        guard let engine = message["engine"], ["codex", "pi", "cloud"].contains(engine),
              let image = message["image"], !image.isEmpty, image.utf8.count <= 16 * 1024 * 1024
        else { throw CocoaError(.fileReadCorruptFile) }
        var request = ["engine": engine, "image": image]
        if engine != "cloud", let model = message["localModel"] {
            guard StudioModels.valid(model)
            else { throw CocoaError(.fileReadCorruptFile) }
            request["localModel"] = model
        }
        if engine == "cloud" {
            for field in ["endpoint", "key", "model"] {
                guard let value = message[field], !value.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                request[field] = value
            }
        }
        return try JSONSerialization.data(withJSONObject: request, options: .withoutEscapingSlashes)
    }

    func generate(_ request: [String: String]) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let input = try Self.payload(request)
            let process = Process()
            process.executableURL = executable
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = searchPath
            process.environment = environment
            let stdin = Pipe(), stdout = Pipe()
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = FileHandle.nullDevice
            try process.run()
            defer { if process.isRunning { process.terminate() } }
            try stdin.fileHandleForWriting.write(contentsOf: input)
            try stdin.fileHandleForWriting.close()
            let output = try stdout.fileHandleForReading.readToEnd()
            process.waitUntilExit()
            guard let output, let json = String(data: output, encoding: .utf8), !json.isEmpty
            else { throw CocoaError(.fileReadCorruptFile) }
            return json
        }.value
    }
}
