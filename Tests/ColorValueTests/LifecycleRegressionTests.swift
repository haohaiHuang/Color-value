import AppKit
import Testing
import WebKit
@testable import ColorValue

@MainActor
@Suite("操作序列与对象释放")
struct LifecycleRegressionTests {
    @Test("逐字提交与直接写入只改变目标槽，只有直接写入清该槽草稿")
    func slots() throws {
        let model = PanelModel()
        let modes = EditorMode.allCases
        var expected = modes.map { model.slot($0) }
        for i in 0..<256 {
            for (index, slot) in modes.enumerated() {
                model.frontDraft = "F"
                model.backDraft = "B"
                for commit in [true, false] {
                    let color = ColorFormat.RGB(i, 255 - i, commit ? index : 255 - index)
                    if commit { model.commitSlot(slot, color) } else { model.setSlot(slot, color) }
                    expected[index] = color
                    try #require(modes.map { model.slot($0) } == expected)
                    try #require(model.frontDraft == (!commit && slot == .front ? nil : "F"))
                    try #require(model.backDraft == (!commit && slot == .back ? nil : "B"))
                }
            }
        }
    }

    @Test("两种外观交错写入所有角色，逐步撤销后恢复原配色，换来源清空历史")
    func undo() throws {
        let model = PanelModel()
        model.changeSource(.preset)
        let roles = PaletteEngine.RoleKey.allCases
        func colors() -> [ColorFormat.RGB] {
            PaletteEngine.Mode.allCases.flatMap { mode in
                let scheme = model.scheme(mode)
                return roles.map { scheme[$0] }
            }
        }
        let initial = colors()
        var snapshots = [[ColorFormat.RGB]]()
        for (index, role) in roles.enumerated() {
            for mode in PaletteEngine.Mode.allCases {
                model.mode = mode
                model.pick = .init(index, mode == .light ? 1 : 2, 233)
                snapshots.append(colors())
                model.fill(role)
                try #require(model.currentScheme[role] == model.pick)
            }
        }
        for previous in snapshots.reversed() {
            try #require(model.hasFillUndo)
            model.undoFill()
            try #require(colors() == previous)
        }
        #expect(!model.hasFillUndo)
        #expect(colors() == initial)
        model.fill(.primary)
        model.changeSource(.derive)
        model.undoFill()
        #expect(!model.anyModified && !model.hasFillUndo)
        #expect(model.toast == .none)
    }

    @Test("工作台、色卡回调和等待中的提示任务不持有已关闭的会话")
    func release() async throws {
        let id = "studio.release." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: id))
        defer { store.removePersistentDomain(forName: id) }
        weak var session: StudioSession?
        weak var model: PanelModel?
        weak var cards: StudioCards?
        weak var palette: WKWebView?
        weak var photo: WKWebView?
        autoreleasepool {
            let studio = StudioSession(shelf: ColorShelf(defaults: store))
            studio.model.fill(.bg)
            session = studio
            model = studio.model
            cards = studio.cards
            palette = studio.workbench
            photo = studio.photoBench
            studio.workbench.stopLoading()
            studio.photoBench.stopLoading()
        }
        for _ in 0..<100 {
            if session == nil, model == nil, cards == nil, palette == nil, photo == nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(session == nil)
        #expect(model == nil)
        #expect(cards == nil)
        #expect(palette == nil)
        #expect(photo == nil)
    }
}
