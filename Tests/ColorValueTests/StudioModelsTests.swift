import Foundation
import Testing
@testable import ColorValue

@Suite("Studio 本机代理模型")
struct StudioModelsTests {
    private func catalog(_ engine: String, script: String, timeout: TimeInterval = 3) throws -> [String] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let command = folder.appendingPathComponent(engine)
        try ("#!/bin/sh\nset -eu\n" + script).write(to: command, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: command.path)
        return try StudioModels.list(engine: engine, path: folder.path + ":/usr/bin:/bin", timeout: timeout)
    }

    @Test("Codex 按顺序初始化、读取分页并忽略通知、隐藏项、重复项和纯文本模型")
    func codex() throws {
        let models = try catalog("codex", script: #"""
        test "$*" = 'app-server --listen stdio://'
        read -r init
        echo "$init" | grep -q 'initialize'
        echo '{"id":1,"result":{}}'
        read -r ready
        echo "$ready" | grep -q 'initialized'
        read -r list
        echo "$list" | grep -q 'model/list'
        echo '{"method":"notice"}'
        echo '{"id":2,"result":{"data":[{"model":"v1","inputModalities":["text","image"]},{"id":"other","inputModalities":["text"]},{"id":"hidden","hidden":true,"inputModalities":["image"]}],"nextCursor":"next-page"}}'
        read -r more
        echo "$more" | grep -q 'next-page'
        echo '{"id":3,"result":{"data":[{"id":"v1","inputModalities":["image"]},{"id":"v2","inputModalities":["image"]},{"id":"-bad","inputModalities":["image"]}],"nextCursor":null}}'
        """#)
        #expect(models == ["v1", "v2"])
    }

    @Test("Pi 只列出可识别的视觉模型，保留供应商及多段 ID")
    func pi() throws {
        let models = try catalog("pi", script: #"""
        echo "$*" | grep -q -- '--offline.*--list-models'
        echo 'provider   model    context max-out thinking images'
        echo 'A  org/vision  128K 12K yes yes'
        echo 'B  org/vision  128K 12K no yes'
        echo 'B  text  128K 12K yes no'
        echo 'B  --flag  128K 12K yes yes'
        """#)
        #expect(models == ["A/org/vision", "B/org/vision"])
        #expect(try StudioModels.piModels("No models available") == [])
        #expect(throws: CocoaError.self) { try StudioModels.piModels("unrecognized format") }
    }

    @Test("命令失败、超时及非代理名称均不返回候选模型")
    func failures() {
        #expect(throws: CocoaError.self) { try catalog("pi", script: "exit 1") }
        #expect(throws: URLError.self) { try catalog("pi", script: "exec sleep 3", timeout: 0.15) }
        #expect(throws: CocoaError.self) { try StudioModels.list(engine: "sh", path: "/bin") }
    }

    @Test("旧 Pi 配置保持原供应商，新配置与 Codex ID 不被重写")
    func profiles() throws {
        let profiles = StudioImport.localProfiles([
            ["id": "pi", "model": "vision"], ["id": "pi", "model": "org/model"],
            ["id": "pi", "model": "GLM/vision", "providerQualified": true], ["id": "codex", "model": "vision"]
        ])
        #expect(profiles.compactMap { $0["model"] as? String } == ["deepseek/vision", "deepseek/org/model", "GLM/vision", "vision"])
        #expect(profiles.allSatisfy { $0["providerQualified"] == nil })
        let input = ["engine": "pi", "image": "YQ==", "localModel": "GLM/vision"]
        let data = try StudioImport.payload(input.merging(["key": "fake"]) { old, _ in old })
        #expect(try JSONSerialization.jsonObject(with: data) as? [String: String] == input)
    }
}
