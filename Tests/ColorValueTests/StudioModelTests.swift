import Foundation
import Testing
@testable import ColorValue

@MainActor
@Suite("Studio 工作台")
struct StudioModelTests {
    @Test("启动页默认拾色，记住 Studio 或拾色，未知值回退到拾色")
    func launchDestination() throws {
        let suite = "studio.tests." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        #expect(LaunchDestination.read(from: store) == .picker)
        for value in [LaunchDestination.studio, .picker] {
            store.set(value.rawValue, forKey: LaunchDestination.key)
            #expect(LaunchDestination.read(from: store) == value)
        }
        store.set("unknown", forKey: LaunchDestination.key)
        #expect(LaunchDestination.read(from: store) == .picker)
    }

    @Test("Studio 历史保留，且不覆盖拾色与对比度初始色")
    func unifiedSessionDefaults() throws {
        let suite = "studio.tests." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let old = ColorFormat.RGB(114, 3, 22)
        ColorShelf(defaults: store).remember(old)
        let studio = StudioSession(shelf: ColorShelf(defaults: store))
        #expect(studio.shelf.recent.first == old)
        #expect(studio.model.pickHex == "#466788")
        #expect(studio.model.front == studio.model.pick)
    }

    @Test("历史按最近去重、限 48 色，收藏独立持久化，清空不误删收藏")
    func shelfPersistence() throws {
        let suite = "studio.tests." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let shelf = ColorShelf(defaults: store)
        let first = ColorFormat.RGB(0, 0, 0)
        for i in 0..<51 { shelf.remember(ColorFormat.RGB(i, 0, 0)) }
        shelf.favorite(first)
        let chosen = ColorFormat.RGB(21, 0, 0)
        shelf.remember(chosen)
        let restored = ColorShelf(defaults: store)
        #expect(restored.recent.first == chosen)
        #expect(restored.recent.count == 48)
        #expect(Set(restored.recent).count == 48)
        #expect(!restored.recent.contains(first))
        restored.clearRecent()
        let cleared = ColorShelf(defaults: store)
        #expect(cleared.recent.isEmpty)
        #expect(cleared.favorites == [first])
        cleared.favorite(first)
        #expect(ColorShelf(defaults: store).favorites.isEmpty)
    }

    @Test("导出采用当前明暗与角色覆盖，CSS 同时保留两套")
    func export() throws {
        let model = PanelModel()
        model.changeSource(.preset)
        model.mode = .dark
        model.pick = ColorFormat.RGB(17, 32, 211)
        model.fill(.primary)
        let hex = model.pickHex
        let data = Data(StudioExport.tokens.text(model).utf8)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
        #expect(json.count == PaletteEngine.RoleKey.allCases.count)
        let primary = try #require(json["primary"]?["$value"] as? [String: Any])
        #expect(primary["hex"] as? String == hex)
        #expect(primary["colorSpace"] as? String == "srgb")
        let components = try #require(primary["components"] as? [Double])
        let expected: [Double] = [17.0 / 255, 32.0 / 255, 211.0 / 255]
        #expect(components == expected)
        #expect(StudioExport.swift.text(model).contains("static let primary = " + ColorFormat.swiftUIString(model.pick)))
        #expect(StudioExport.tailwind.text(model).contains("--color-primary: \(hex);"))
        #expect(StudioExport.markdown.text(model).contains(hex))
        let css = StudioExport.css.text(model)
        #expect(css.contains(ColorFormat.hexString(model.scheme(.light).primary)))
        #expect(css.contains(hex))
        model.undoFill()
        #expect(!StudioExport.tailwind.text(model).contains(hex))
    }
}

extension StudioModelTests {
    @Test("多个角色可独立锁定；明暗互不干扰，解锁可撤销")
    func lockedRoles() {
        let model = PanelModel()
        let before = model.currentScheme
        model.toggleLock(.primary)
        model.toggleLock(.bg)
        model.pick = ColorFormat.RGB(22, 184, 201)
        #expect(model.currentScheme.primary == before.primary)
        #expect(model.currentScheme.bg == before.bg)
        #expect(model.currentScheme.accent != before.accent)
        let derived = PaletteEngine.deriveScheme(model.pick, .dark)
        #expect(model.scheme(.dark) == derived)
        model.toggleLock(.primary)
        #expect(model.currentScheme.primary == model.pick)
        model.undoFill()
        #expect(model.currentScheme.primary == before.primary)
        model.restore(.bg)
        #expect(!model.isModified(.light, .bg))
        #expect(model.currentScheme.primary == before.primary)
        model.restoreAll()
        #expect(model.currentScheme == PaletteEngine.deriveScheme(model.pick, .light))
    }
}

extension StudioModelTests {
    @Test("保存并重载方案时保留角色锁、明暗和预设，重新打开仍可编辑")
    func savedPalette() throws {
        let name = "studio.boards.tests." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        let source = PanelModel()
        source.fill(.accent)
        source.toggleLock(.text)
        source.mode = .dark
        source.toggleLock(.secondary)
        source.pick = ColorFormat.RGB(58, 154, 172)
        let board = StudioBoard(name: "Lake", model: source)
        ColorShelf(defaults: store).save(board)
        let restored = ColorShelf(defaults: store)
        let first = try #require(restored.boards.first)
        let target = PanelModel()
        target.changeSource(.preset)
        first.restore(target)
        #expect(target.cssText() == source.cssText())
        #expect(target.deriveAnchor == .accent)
        #expect(target.mode == .dark)
        #expect(target.fills == source.fills)
        #expect(target.hasFillUndo == false)
        restored.remove(first)
        #expect(ColorShelf(defaults: store).boards.isEmpty)
        source.changeSource(.preset)
        source.changeStyle(PaletteEngine.Style.all[2])
        source.fill(.danger)
        StudioBoard(name: "Warm", model: source).restore(target)
        #expect(target.cssText() == source.cssText())
    }

    @Test("端侧解释只接受允许的操作并拒绝矛盾指令")
    func localOutput() {
        #expect(StudioAssistant.validated("softer, white background, body text, AAA") != nil)
        #expect(StudioAssistant.validated("darker, brighter") == nil)
        #expect(StudioAssistant.validated("NONE") == nil)
        #expect(StudioAssistant.validated("arbitrary text, softer") == nil)
    }
}

extension StudioModelTests {
    @Test("从图片或桌面色卡提取明暗方案，预览与导出共享实测色")
    func extractedPalette() throws {
        let black = ColorFormat.RGB(0, 0, 0)
        let white = ColorFormat.RGB(255, 255, 255)
        let red = ColorFormat.RGB(204, 24, 38)
        #expect(StudioSeed([]) == nil)
        let seed = try #require(StudioSeed([black, red, white]))
        let model = PanelModel()
        model.changeSource(.preset)
        seed.apply(to: model)
        #expect(model.mode == .dark)
        #expect(model.currentScheme.bg == black)
        #expect(model.currentScheme.text == white)
        #expect(model.currentScheme.primary == red)
        #expect(StudioExport.tailwind.text(model).contains("--color-primary: #CC1826;"))
        let solid = try #require(StudioSeed([white]))
        solid.apply(to: model)
        #expect(model.mode == .light)
        #expect(model.currentScheme.bg == white)
        #expect(model.currentScheme.text != white)
    }
}
