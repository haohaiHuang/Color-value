import AppKit
import SwiftUI
import Testing
@testable import ColorValue

@Suite("午后图片取色")
struct DeskPaletteTests {
    typealias RGB = ColorFormat.RGB

    private func document(_ colors: [RGB], alpha: UInt8 = 255) throws -> StudioImageDocument {
        let bytes = colors.flatMap { [UInt8($0.r), UInt8($0.g), UInt8($0.b), alpha] }
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        let image = try #require(CGImage(width: colors.count, height: 1, bitsPerComponent: 8, bitsPerPixel: 32,
                                         bytesPerRow: colors.count * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let raster = try #require(StudioRaster(image))
        return StudioImageDocument(name: "Test", sourceURL: nil, raster: raster, swatches: raster.swatches())
    }

    @Test("取样点与像素一致，浅底深字，CSS 顺序与色带一致")
    func extraction() throws {
        let colors = [RGB(244,241,221), RGB(172,162,144), RGB(67,117,88), RGB(119,131,140), RGB(30,30,31)]
        let raster = try document(colors).raster
        let palette = try #require(DeskPalette.extract(raster))
        #expect(palette.picks.count == 5)
        #expect(Set(palette.picks.map(\.color)) == Set(colors))
        #expect(palette[0] == colors.first)
        #expect(palette[4] == colors.last)
        for (i, pick) in palette.picks.enumerated() {
            let point = try #require(pick.point)
            #expect(pick.color == raster.sample(at: point))
            #expect(palette.css.contains("--" + DeskPalette.keys[i] + ": " + ColorFormat.hexString(pick.color) + ";"))
        }
        #expect(palette.hex.split(separator: "\n").count == 5)
    }

    @Test("纯色不伪造衍生色，透明像素不计入色板")
    func singleColor() throws {
        let color = RGB(42, 58, 16)
        let raster = try document([color]).raster
        let palette = try #require(DeskPalette.extract(raster))
        #expect(palette.picks.map(\.color) == Array(repeating: color, count: 5))
        let blank = try document([color], alpha: 0)
        #expect(DeskPalette.extract(blank.raster) == nil)
    }

    @MainActor @Test("拖动只占一个撤销步骤，换图后可以回到原图与原色")
    func undo() throws {
        let first = try document([RGB(0,0,0), RGB(255,255,255), RGB(50,80,20)])
        let second = try document([RGB(230,60,144)])
        let desk = DeskSession()
        let palette = try #require(DeskPalette.extract(first.raster))
        desk.install(first, palette: palette)
        desk.sample(CGPoint(x: 0.5, y: 0.5), index: 0)
        desk.sample(CGPoint(x: 0, y: 0.5), index: 0)
        desk.finishDrag()
        #expect(desk.canUndo)
        #expect(desk.board?.palette[0] == RGB(0,0,0))
        desk.undo()
        #expect(desk.board?.palette == palette)
        #expect(!desk.canUndo)
        desk.change(DeskPick(color: RGB(17,18,19)), at: 2)
        #expect(desk.board?.palette.picks[2].point == nil)
        #expect(desk.board?.palette[3] == palette[3])
        desk.install(second, palette: try #require(DeskPalette.extract(second.raster)))
        desk.undo()
        #expect(desk.board?.document.id == first.id)
        #expect(desk.board?.palette[2] == RGB(17,18,19))
    }

    @Test("内置图与唱片资源存在，重新提取仍对应真实像素")
    func resources() async throws {
        let doc = try #require(await StudioImageDocument.read(.file(DeskAsset.url("Courtyard")), name: "Demo"))
        let art = try #require(await StudioImageDocument.read(.file(DeskAsset.url("Vinyl")), name: "Album"))
        #expect(art.raster.sample(at: CGPoint(x: 0.99, y: 0.02)) == nil)
        let initial = try #require(DeskPalette.extract(doc.raster))
        let next = try #require(DeskPalette.extract(doc.raster, variation: 1))
        #expect(initial != next)
        #expect(Contrast.ratio(initial[0], initial[4]) >= 4.5)
        for p in next.picks {
            let position = try #require(p.point)
            #expect(p.color == doc.raster.sample(at: position))
        }
    }

    @MainActor @Test("示例五色来自原图，所有产品模板都能按当前背景渲染")
    func previews() async throws {
        let doc = try #require(await StudioImageDocument.read(.file(DeskAsset.url("Courtyard")), name: "Demo"))
        let palette = try #require(DeskPalette.example(doc.raster))
        #expect(Set(palette.picks.map(\.color)).count == 5)
        for pick in palette.picks {
            let point = try #require(pick.point)
            #expect(doc.raster.sample(at: point) == pick.color)
        }
        for template in DeskTemplate.allCases {
            let view = DeskPreview(template: template, palette: palette) { _ in }.frame(width: 418, height: 472)
            let bitmap = try #require(ImageRenderer(content: view).cgImage)
            let raster = try #require(StudioRaster(bitmap))
            #expect(raster.sample(at: .zero) == palette[0])
            #expect(raster.swatches().count > 1)
        }
    }

    @Test("截图中极少量的亮色控件不应抢占主色")
    func screenshot() async throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("docs/hero.png")
        let doc = try #require(await StudioImageDocument.read(.file(url), name: "Screenshot"))
        let palette = try #require(DeskPalette.extract(doc.raster))
        #expect(Contrast.ratio(palette[0], palette[2]) > 3, "主色应区别于白底，实际色板为 \(palette.hex)")
        #expect(ColorFormat.hsv(palette[1]).sat < 0.45, "大面积衬色不应选中细小的荧光色滑杆，实际色板为 \(palette.hex)")
        #expect(palette[2].r > palette[2].g, "主体应为酒红色系，实际色板为 \(palette.hex)")
    }

    @MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["STUDIO_DESK_CAPTURE"] == "1"))
    func captureDesk() async throws {
        let suite = "studio.capture." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let shelf = ColorShelf(defaults: store)
        for i in 0..<48 { shelf.remember(RGB(i * 4, i * 3, 95)) }
        let studio = StudioSession(shelf: shelf)
        let doc = try #require(await StudioImageDocument.read(.file(DeskAsset.url("Courtyard")), name: "Demo"))
        await studio.desk.accept(doc)
        let door = CGRect(x: 297.0 / 487, y: 102.0 / 390, width: 95.0 / 487, height: 217.0 / 390)
        let region = try #require(doc.raster.region(for: door))
        let target = try #require(StudioCanvas.sourceColor(in: doc.raster, selection: door))
        let accent = try #require(studio.desk.board?.palette[3])
        let result = try #require(await doc.raster.recolor(region: region, target: target, replacement: accent))
        #expect(result.matchedPixels > 0)
        let url = URL(fileURLWithPath: ".build/Studio67-Photo.png")
        try await StudioImageDocument.savePNG(result.image, to: url)
        let saved = try #require(await StudioImageDocument.read(.file(url), name: "Photo"))
        #expect(saved.raster.sample(at: .zero) == doc.raster.sample(at: .zero))
        let panel = CGPoint(x: 0.7, y: 0.7)
        #expect(saved.raster.sample(at: panel) != doc.raster.sample(at: panel))
        for (w, h) in [(1150,708), (860,576), (1440,884)] {
            let content = StudioDesk(studio: studio, desk: studio.desk, source: studio.desk.source, model: studio.model)
                .environment(\.colorScheme, .light).frame(width: CGFloat(w), height: CGFloat(h))
            let renderer = ImageRenderer(content: content)
            let bitmap = try #require(renderer.cgImage)
            #expect(bitmap.width == w && bitmap.height == h)
            try await StudioImageDocument.savePNG(bitmap, to: URL(fileURLWithPath: ".build/Desk-\(w).png"))
        }
    }
}

extension DeskPaletteTests {
    @MainActor private func workbench() throws -> DeskSession {
        let desk = DeskSession()
        let image = try document([RGB(242,240,235), RGB(193,173,141), RGB(86,99,74), RGB(126,112,101), RGB(30,28,26)])
        desk.install(image, palette: try #require(DeskPalette.extract(image.raster)))
        return desk
    }

    @MainActor @Test("选择和换模板不改颜色，调任一角色只改这个角色，拖动一次只撤销一次")
    func isolation() throws {
        let desk = try workbench()
        let before = try #require(desk.board)
        for (index, role) in DeskPalette.roles.enumerated() {
            desk.selected = index
            desk.template = index.isMultiple(of: 2) ? .chat : .tasks
            #expect(desk.current == before.palette.scheme[role])
            #expect(!desk.canUndo)
            desk.beginEditing()
            desk.editColor(RGB(109,82,93))
            desk.editColor(RGB(42,114,121))
            desk.finishDrag()
            let after = try #require(desk.board)
            var expected = before.palette.scheme
            expected[role] = RGB(42,114,121)
            #expect(after.palette.scheme == expected)
            #expect(after.alternate == before.alternate)
            #expect(after.samples == before.samples)
            #expect(after.output().currentScheme == expected)
            desk.undo()
            #expect(desk.board?.palette == before.palette)
            #expect(!desk.canUndo)
        }
    }

    @MainActor @Test("换参考图和重新提取不替换颜色，主动使用整套后可分别撤销配色与换图")
    func imageSource() async throws {
        let desk = try workbench()
        desk.selected = 4
        desk.editColor(RGB(12,43,46))
        let original = try #require(desk.board)
        let second = try document([RGB(10,18,24), RGB(140,161,182), RGB(218,224,234)])
        await desk.accept(second)
        await desk.refresh()
        #expect(desk.board?.document.id == second.id)
        #expect(desk.source.document?.id == second.id)
        #expect(desk.selected == 4)
        #expect(desk.board?.palette == original.palette)
        let samples = try #require(desk.board?.samples)
        desk.useImage()
        #expect(desk.board?.palette == samples)
        desk.undo()
        #expect(desk.board?.palette == original.palette)
        #expect(desk.source.document?.id == second.id)
        desk.undo()
        #expect(desk.source.document?.id == original.document.id)
        #expect(desk.board?.palette == original.palette)
        let blank = try document([RGB(0,0,0)], alpha: 0)
        desk.source.restore(blank)
        await desk.accept(blank)
        #expect(desk.source.document?.id == original.document.id)
        #expect(desk.board?.palette == original.palette)
    }

    @MainActor @Test("配色和试色共用文档，换场景保留选区，独立取色和对比不改方案")
    func sharedWorkspace() async throws {
        let studio = StudioSession()
        let desk = studio.desk
        let doc = try document([RGB(255,255,255), RGB(26,52,78)])
        await desk.accept(doc)
        #expect(studio.image === desk.source)
        desk.selected = 3
        desk.editColor(RGB(57,104,62))
        let before = try #require(desk.board)
        studio.image.edit.selection = CGRect(x: 0, y: 0, width: 1, height: 1)
        studio.image.edit.target = RGB(26,52,78)
        studio.navigate(.image)
        let image = try #require(studio.image.document)
        let rect = try #require(studio.image.edit.selection)
        let region = try #require(image.raster.region(for: rect))
        let replacement = try #require(desk.current)
        let result = try #require(await image.raster.recolor(region: region, target: RGB(26,52,78), replacement: replacement))
        #expect(result.matchedPixels == 1)
        #expect(StudioRaster(result.image)?.sample(at: CGPoint(x: 1, y: 0)) == before.palette[3])
        studio.navigate(.contrast)
        #expect(studio.model.front == before.palette[4])
        #expect(studio.model.back == before.palette[0])
        studio.model.setSlot(.pick, RGB(33,66,99))
        studio.model.setSlot(.front, RGB(70,80,30))
        studio.navigate(.palette)
        #expect(desk.board?.palette == before.palette)
        #expect(studio.image.edit.selection == rect)
        #expect(desk.selected == 3)
        #expect(image.id == before.document.id)
    }

    @MainActor @Test("修改明暗方案，保存重载后所有角色、锁定、CSS 和令牌一致")
    func delivery() throws {
        let desk = try workbench()
        desk.editColor(RGB(33,66,99))
        desk.toggleLock(2)
        desk.generate(style: PaletteEngine.Style.all[0])
        #expect(desk.board?.palette[2] == RGB(33,66,99))
        desk.switchMode(.dark)
        desk.selected = 8
        desk.editColor(RGB(213,221,215))
        desk.selected = 4
        desk.editColor(RGB(201,202,203))
        let board = try #require(desk.board)
        let saved = try JSONDecoder().decode(StudioBoard.self, from: JSONEncoder().encode(board.saved("Test")))
        desk.generate(style: PaletteEngine.Style.all[1])
        desk.restore(saved)
        let restored = try #require(desk.board)
        #expect(restored.mode == .dark)
        #expect(restored.locks == board.locks)
        #expect(restored.palette.scheme == board.palette.scheme)
        #expect(restored.alternate.scheme == board.alternate.scheme)
        let output = restored.output()
        #expect(output.scheme(.light).primary == RGB(33,66,99))
        #expect(output.currentScheme.onPrimary == RGB(213,221,215))
        #expect(StudioExport.css.text(output).contains("#214263"))
        #expect(StudioExport.tokens.text(output).contains("#C9CACB"))
        #expect(restored.palette.css.contains("--text: #C9CACB"))
    }

    @MainActor @Test("对比采用一次只修改文字和背景，撤销一步恢复")
    func repair() throws {
        let desk = try workbench()
        let before = try #require(desk.board)
        let pair = StudioContrastPair(foreground: RGB(118,118,118), background: RGB(255,255,255))
        desk.applyRepair(pair)
        var expected = before.palette.scheme
        expected.text = pair.foreground
        expected.bg = pair.background
        #expect(desk.board?.palette.scheme == expected)
        #expect(desk.board?.output().currentScheme == expected)
        desk.undo()
        #expect(desk.board?.palette == before.palette)
        #expect(!desk.canUndo)
    }
}

extension DeskPaletteTests {
    @MainActor @Test("最近取色只展示一行，保留完整历史且再次取色能回到首位")
    func recentLimit() throws {
        let suite = "studio.limit." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let shelf = ColorShelf(defaults: store)
        #expect(shelf.visibleRecent.isEmpty)
        for i in 0..<55 { shelf.remember(RGB(20, i, 60)) }
        #expect(shelf.visibleRecent == (49...54).reversed().map { RGB(20, $0, 60) })
        shelf.remember(RGB(20, 13, 60))
        let restored = ColorShelf(defaults: store)
        #expect(restored.recent.count == 48)
        #expect(restored.visibleRecent.count == 6)
        #expect(restored.visibleRecent.first == RGB(20, 13, 60))
        #expect(Set(restored.recent).count == 48)
    }

    @MainActor @Test("直接框选只从框内找主色，手动指定优先，透明或空选区没有源色")
    func automaticSource() throws {
        let light = RGB(243,228,209), dark = RGB(37,46,49)
        let raster = try document([dark, dark, dark, light, light, dark]).raster
        let selection = CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        #expect(StudioCanvas.sourceColor(in: raster, selection: selection) == light)
        #expect(StudioCanvas.sourceColor(in: raster, selection: selection, sampledPoint: .zero) == dark)
        #expect(StudioCanvas.sourceColor(in: raster, selection: .zero) == nil)
        let clear = try document([light, light], alpha: 0).raster
        #expect(StudioCanvas.sourceColor(in: clear, selection: selection) == nil)
    }

    @Test("换色渐变平滑，框外和无匹配区域保留原图")
    func recolorFalloff() async throws {
        let target = RGB(100, 100, 100), replacement = RGB(100, 180, 100)
        let raster = try document([0, 24, 25, 40, 56, 0].map { RGB(100 + $0, 100, 100) }).raster
        let result = try #require(await raster.recolor(region: .init(columns: 0..<5, rows: 0..<1),
                                                       target: target, replacement: replacement))
        let preview = try #require(StudioRaster(result.image))
        let greens = try (0..<6).map { i in
            try #require(preview.sample(at: CGPoint(x: (Double(i) + 0.5) / 6, y: 0))).g
        }
        #expect(greens[0] == 180 && greens[1] == 180 && greens[2] >= 179)
        #expect(greens[3] > 100 && greens[3] < greens[2])
        #expect(greens[4] == 100 && greens[5] == 100)
        let unmatched = try #require(await raster.recolor(region: .init(columns: 2..<5, rows: 0..<1),
                                                          target: target, replacement: replacement))
        #expect(unmatched.matchedPixels == 0)
        #expect(StudioRaster(unmatched.image)?.sample(at: CGPoint(x: 0.5, y: 0)) == RGB(140,100,100))
    }

    @MainActor @Test("横版手记、竖版海报和看板独立画幅；看板随可用区域放大")
    func responsiveScenes() async throws {
        let doc = try #require(await StudioImageDocument.read(.file(DeskAsset.url("Courtyard")), name: "Demo"))
        let palette = try #require(DeskPalette.example(doc.raster))
        #expect(DeskTemplate.journal.exportSize == CGSize(width: 640, height: 400))
        #expect(DeskTemplate.poster.exportSize == CGSize(width: 640, height: 800))
        #expect(DeskTemplate.dashboard.exportSize == CGSize(width: 640, height: 480))
        for item in [DeskTemplate.journal, .poster, .dashboard] {
            for size in [CGSize(width: 374, height: 360), CGSize(width: 574, height: 490),
                         CGSize(width: 850, height: 650), item.exportSize] {
                let view = DeskPreview(template: item, palette: palette) { _ in }
                    .frame(width: size.width, height: size.height)
                let bitmap = try #require(ImageRenderer(content: view).cgImage)
                #expect(bitmap.width == Int(size.width))
                #expect(bitmap.height == Int(size.height))
                let raster = try #require(StudioRaster(bitmap))
                if item == .dashboard {
                    let grid = (1...9).flatMap { x in (1...9).map { y in CGPoint(x: Double(x) / 10, y: Double(y) / 10) } }
                    #expect(grid.filter { raster.sample(at: $0) != palette[0] }.count >= 65)
                }
                if ProcessInfo.processInfo.environment["STUDIO_DESK_CAPTURE"] == "1" {
                    let name = ".build/Scene-\(item.rawValue)-\(bitmap.width).png"
                    try await StudioImageDocument.savePNG(bitmap, to: URL(fileURLWithPath: name))
                }
            }
        }
    }
}
