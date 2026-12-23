import Foundation
import Testing
@testable import ColorValue

@Suite("面板模型")
@MainActor
struct PanelModelTests {
    @Test("对比度前景与主面板共用初始色，后续取色保留手动设定")
    func contrastDefaults() {
        let model = PanelModel()
        #expect(model.pickHex == "#466788")
        #expect(model.front == model.pick)
        #expect(model.back == ColorFormat.RGB(255, 255, 255))

        let custom = ColorFormat.RGB(12, 34, 56)
        model.commitSlot(.front, custom)
        model.setSlot(.pick, ColorFormat.RGB(98, 76, 54))
        #expect(model.front == custom)
    }

    @Test("审计 07：预设连续改 A/B/C 可按 C→B→A 逐级撤销")
    func multiStepUndo() {
        let model = PanelModel()
        model.changeSource(.preset)
        model.fill(.bg)
        model.fill(.text)
        model.fill(.accent)
        #expect(model.fills.count == 3)
        model.undoFill()
        #expect(model.fills.count == 2 && model.hasFillUndo)
        model.undoFill()
        #expect(model.fills.count == 1 && model.hasFillUndo)
        model.undoFill()
        #expect(model.fills.isEmpty && !model.hasFillUndo)
    }

    @Test("审计 10：小可视区封顶到可见高（可滚动），正常屏保持 605")
    func heightCap() {
        #expect(PanelModel.targetContentHeight(aux: .palette, visibleHeight: 1320) == 605)
        #expect(!PanelModel.isHeightCapped(.palette, visibleHeight: 1320))
        #expect(PanelModel.targetContentHeight(aux: .palette, visibleHeight: 480) == 480)
        #expect(PanelModel.isHeightCapped(.palette, visibleHeight: 480))
        #expect(PanelModel.targetContentHeight(aux: nil, visibleHeight: 480) == 480)
        // 下限 320 保底
        #expect(PanelModel.targetContentHeight(aux: nil, visibleHeight: 200) == 320)
        #expect(PanelModel.isHeightCapped(nil, visibleHeight: 200))
    }

    @Test("审计 T1：格式选择边界——未知/重复/空值/旧版 8 项封顶/1-5 锁")
    func formatSelectionEdges() {
        let saved = PanelModel.enabledFormatsStorage
        defer {
            PanelModel.enabledFormatsStorage = saved
            UserDefaults.standard.set(saved, forKey: PanelToken.Defaults.formatsStorageKey)
        }
        // 未知值过滤 + 重复去重 + 固定行序
        #expect(PanelModel.resolvedEnabledFormats(from: "oklch,foo,rgb,rgb,unknown") == ["rgb", "oklch"])
        // 空值回退默认
        #expect(PanelModel.resolvedEnabledFormats(from: "") == ["rgb", "hsl", "oklch"])
        // 旧版 8 项存量：读路径封顶 5（按固定行序取前 5）
        let all = PanelToken.Defaults.formatOrder
        #expect(PanelModel.resolvedEnabledFormats(from: all.joined(separator: ","))
            == Array(all.prefix(5)))

        PanelModel.enabledFormatsStorage = "rgb,hsl,oklch"
        let model = PanelModel()
        #expect(!model.formatLocked("rgb"))
        #expect(!model.formatLocked("hex"))
        model.setFormat("hex", enabled: true)
        model.setFormat("hsb", enabled: true)
        #expect(model.enabledFormats.count == 5)
        // 满 5 项：未勾选锁死、已勾选可减
        #expect(model.formatLocked("swiftui"))
        #expect(!model.formatLocked("rgb"))
        model.setFormat("swiftui", enabled: true)
        #expect(model.enabledFormats.count == 5)
        // 减到 1 项后末项锁死（至少保留 1 项）
        for key in ["rgb", "hsl", "oklch", "hex"] { model.setFormat(key, enabled: false) }
        #expect(model.enabledFormats.count == 1)
        #expect(model.formatLocked(model.enabledFormats[0]))
        model.setFormat(model.enabledFormats[0], enabled: false)
        #expect(model.enabledFormats.count == 1)
    }

    @Test("Studio 色卡在灰阶和常用色上取对比度更高的黑白字")
    func swatchInk() {
        let black = ColorFormat.RGB(0, 0, 0)
        let white = ColorFormat.RGB(255, 255, 255)
        let grays = (0...255).map { ColorFormat.RGB($0, $0, $0) }
        for color in grays + PanelToken.presets {
            let ink = PanelToken.liveInkIsWhite(color) ? white : black
            let ratio = Contrast.ratio(color, ink)
            #expect(ratio == max(Contrast.ratio(color, black), Contrast.ratio(color, white)))
            #expect(ratio >= Contrast.normalAA)
        }
    }

    @Test("审计 07 补充：锚点 / 跨明暗 / 单项还原 / 还原全部 / 切来源与风格")
    func undoAcrossScenarios() {
        let model = PanelModel()
        // 衍生锚点可撤销
        model.changeSource(.derive)
        model.fill(.bg)
        #expect(model.deriveAnchor == .bg && model.anyModified)
        model.undoFill()
        #expect(model.deriveAnchor == .primary && !model.anyModified)

        // 跨明暗：填在 light，切 dark 再填，撤销只回退 dark 那步
        model.changeSource(.preset)
        model.mode = .light
        model.fill(.bg)
        model.mode = .dark
        model.fill(.text)
        #expect(model.fills.count == 2)
        model.undoFill()
        #expect(model.fills.count == 1)
        // 单项还原只作用于当前明暗
        model.restore(.bg)
        #expect(model.fills.count == 1)
        model.mode = .light
        model.restore(.bg)
        #expect(model.fills.isEmpty)

        // 还原全部 + 清栈
        model.fill(.bg)
        model.fill(.text)
        model.restoreAll()
        #expect(model.fills.isEmpty && !model.hasFillUndo && model.deriveAnchor == .primary)

        // 切来源 / 切风格清空
        model.fill(.bg)
        model.changeSource(.derive)
        #expect(model.fills.isEmpty && !model.hasFillUndo)
        model.changeSource(.preset)
        model.fill(.bg)
        model.changeStyle(PaletteEngine.Style.all[1])
        #expect(model.fills.isEmpty && !model.hasFillUndo)
    }
}
