import Darwin
import Foundation

/// Read only the local CLI catalog. No image, prompt or cloud credentials enter this path.
enum StudioModels {
    static func valid(_ model: String) -> Bool {
        model.range(of: #"\A[a-zA-Z0-9][a-zA-Z0-9._:/-]{0,127}\z"#, options: .regularExpression) != nil
    }

    static func piModels(_ table: String) throws -> [String] {
        let rows = table.split(whereSeparator: \.isNewline).map { $0.split(whereSeparator: \.isWhitespace) }
        guard let header = rows.first, let provider = header.firstIndex(of: "provider"),
              let model = header.firstIndex(of: "model"), let images = header.firstIndex(of: "images")
        else {
            if table.hasPrefix("No models") { return [] }
            throw CocoaError(.fileReadCorruptFile)
        }
        return rows.dropFirst().compactMap { row in
            guard row.count == header.count, row[images] == "yes",
                  row[provider].range(of: #"^[a-zA-Z0-9][a-zA-Z0-9._-]*$"#, options: .regularExpression) != nil,
                  valid(String(row[model])) else { return nil }
            return "\(row[provider])/\(row[model])"
        }
    }

    static func list(engine: String, path: String, timeout: TimeInterval = 12) throws -> [String] {
        guard ["codex", "pi"].contains(engine),
              let executable = path.split(separator: ":").filter({ $0.hasPrefix("/") })
                .map({ "\($0)/\(engine)" }).first(where: FileManager.default.isExecutableFile(atPath:))
        else { throw CocoaError(.fileNoSuchFile) }
        let process = Process(), stdin = Pipe(), stdout = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = engine == "codex" ? ["app-server", "--listen", "stdio://"] :
            ["--offline", "--no-extensions", "--no-mcp", "--no-context-files", "--no-skills",
             "--no-prompt-templates", "--no-approve", "--list-models"]
        process.environment = ProcessInfo.processInfo.environment.merging(["PATH": path, "NO_COLOR": "1"]) { _, new in new }
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        try process.run()
        let input = stdin.fileHandleForWriting, output = stdout.fileHandleForReading
        defer {
            try? input.close()
            if process.isRunning { process.terminate() }
        }
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var buffer = Data(), total = 0
        func readChunk() throws -> Bool {
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            var fd = pollfd(fd: output.fileDescriptor, events: Int16(POLLIN), revents: 0)
            guard remaining > 0, poll(&fd, 1, Int32(remaining * 1000)) > 0 else { throw URLError(.timedOut) }
            let data = output.availableData
            total += data.count
            guard total <= 4 * 1024 * 1024 else { throw CocoaError(.fileReadTooLarge) }
            buffer.append(data)
            return !data.isEmpty
        }
        func send(_ message: [String: Any]) throws {
            var data = try JSONSerialization.data(withJSONObject: message, options: .withoutEscapingSlashes)
            data.append(10)
            try input.write(contentsOf: data)
        }
        func response(_ id: Int) throws -> [String: Any] {
            while true {
                guard let end = buffer.firstIndex(of: 10) else {
                    guard try readChunk() else { throw CocoaError(.fileReadCorruptFile) }
                    continue
                }
                let object = try JSONSerialization.jsonObject(with: buffer[..<end]) as? [String: Any]
                buffer.removeSubrange(...end)
                // Notifications can arrive between JSON-RPC replies.
                guard object?["id"] as? Int == id else { continue }
                guard let result = object?["result"] as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
                return result
            }
        }
        var models: [String] = []
        if engine == "codex" {
            try send(["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "colorvalue", "version": "1"]]])
            _ = try response(1)
            try send(["method": "initialized"])
            var id = 2, params: [String: Any] = ["limit": 100, "includeHidden": false]
            repeat {
                try send(["id": id, "method": "model/list", "params": params])
                let page = try response(id)
                guard let items = page["data"] as? [[String: Any]] else { throw CocoaError(.fileReadCorruptFile) }
                for item in items where item["hidden"] as? Bool != true {
                    if (item["inputModalities"] as? [String])?.contains("image") == true,
                       let name = (item["model"] ?? item["id"]) as? String { models.append(name) }
                }
                guard let cursor = page["nextCursor"] as? String, !cursor.isEmpty else { break }
                params["cursor"] = cursor
                id += 1
            } while true
        }
        try input.close()
        while try readChunk() {}
        while process.isRunning {
            guard ProcessInfo.processInfo.systemUptime < deadline else { throw URLError(.timedOut) }
            Thread.sleep(forTimeInterval: 0.01)
        }
        guard process.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
        if engine == "pi" { models = try piModels(String(decoding: buffer, as: UTF8.self)) }
        var seen = Set<String>()
        return models.filter { valid($0) && seen.insert($0).inserted }
    }
}
