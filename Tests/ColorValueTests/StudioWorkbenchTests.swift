import AppKit
import Testing
import WebKit
@testable import ColorValue

@Suite("Studio 正式工作台")
@MainActor
struct StudioWorkbenchTests {
    @Test("当前五色保存到原生色板，顺序、重复颜色和名称均保留")
    func savedSwatches() throws {
        let id = "studio.workbench." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: id))
        defer { store.removePersistentDomain(forName: id) }
        let colors = ["#123456", "#FFFFFF", "#FFDDEE", "#123456", "#000000"]
        let saved = try #require(StudioBoard(workbenchName: "测试", colors: colors))
        ColorShelf(defaults: store).save(saved)
        let board = try #require(ColorShelf(defaults: store).boards.first)
        #expect(board.name == "测试")
        #expect(board.workbenchColors == colors)
        #expect(StudioBoard(workbenchName: "错误", colors: ["#FFFFFF"]) == nil)
        #expect(StudioBoard(workbenchName: "错误", colors: Array(repeating: "?", count: 5)) == nil)
    }

    @Test("本地代理只收到选定的引擎和图片，云服务参数仅在选中时传入")
    func importIsolation() throws {
        var message = ["engine": "pi", "image": "YQ==", "key": "fake", "endpoint": "https://example.org/v1/chat/completions", "model": "fixture"]
        for name in ["pi", "codex", "cloud"] {
            message["engine"] = name
            let data = try StudioImport.payload(message)
            let payload = try #require(JSONSerialization.jsonObject(with: data) as? [String: String])
            #expect(payload == (name == "cloud" ? message : ["engine": name, "image": "YQ=="]))
        }
        message["key"] = nil
        #expect(throws: CocoaError.self) { try StudioImport.payload(message) }
        message["engine"] = "other"
        #expect(throws: CocoaError.self) { try StudioImport.payload(message) }
    }

    @Test("应用内 WebKit 加载六个作品、接通原生色库、切页保持编辑、撤销和无 AI 限制")
    func desktop() async throws {
        _ = NSApplication.shared
        let id = "studio.web." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: id))
        defer { store.removePersistentDomain(forName: id) }
        let shelf = ColorShelf(defaults: store)
        shelf.remember(.init(40, 110, 91))
        let studio = StudioSession(shelf: shelf)
        let web = studio.workbench
        web.frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        for _ in 0..<150 {
            if !web.isLoading, web.title != nil { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(web.title == "拾色 Studio · 配色工作台")
        func js(_ script: String) async throws -> String {
            try await withCheckedThrowingContinuation { continuation in
                web.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { result in
                    continuation.resume(with: result.map { $0 as? String ?? "unexpected response" })
                }
            }
        }
        #expect(try await js("""
            const title = document.querySelector('.brand h1')
            const faces = await document.fonts.load('22px "Studio WenKai"', '拾色')
            return String(faces.length === 1 && faces[0].status === 'loaded'
                && getComputedStyle(title).fontFamily.includes('Studio WenKai')
                && !getComputedStyle(title.querySelector('span')).fontFamily.includes('Studio WenKai'))
            """) == "true")
        #expect(try await js("""
            const rgbHex = css => hex(css.match(/[0-9]+/g).map(Number))
            const meets = (el, bg) => ratio(rgbHex(getComputedStyle(el).color), bg) >= 7
            const header = rgbHex(getComputedStyle($('.head')).backgroundColor)
            if (!['.brand h1', '.brand h1 span'].every(s => meets($(s), header))) return 'title'
            const original = $('#hex').value
            const sample = $('.tone')
            const swatch = getComputedStyle(sample).backgroundColor
            for (const color of ['#FFFFFF', '#000000', '#777777', '#757575', '#8E8E93', '#347B73', '#FF0000']) {
                for (const [area, label] of [[$('#paint'), $('#hex')], [sample, sample.querySelector('span')]]) {
                    paintReadout(area, color)
                    area.getAnimations().forEach(animation => animation.finish())
                    const style = getComputedStyle(label)
                    const bounds = label.getBoundingClientRect(), box = area.getBoundingClientRect()
                    const contrast = ratio(rgbHex(style.color), color)
                    const best = Math.max(ratio('#000000', color), ratio('#FFFFFF', color))
                    if (rgbHex(getComputedStyle(area).backgroundColor) !== color) return color
                    if (style.backgroundColor !== 'rgba(0, 0, 0, 0)' || style.boxShadow !== 'none'
                        || bounds.top < box.top || bounds.bottom > box.bottom
                        || contrast < 4.5 || contrast !== best) return 'readout ' + color
                    if (area === sample) {
                        const value = sample.nextElementSibling
                        const canvas = getComputedStyle($('.work')).backgroundImage.match(/rgb[(][^)]+[)]/g)
                        if (Math.abs(box.height - Math.max(42, Math.min(54, innerHeight * .056))) > .1
                            || Math.abs(value.getBoundingClientRect().top - box.bottom - 5) > .1
                            || !canvas?.every(stop => meets(value, rgbHex(stop)))) return 'swatch ' + color
                    }
                }
            }
            paintReadout($('#paint'), original)
            paintReadout(sample, rgbHex(swatch))
            return 'ok'
            """) == "ok")
        #expect(try await js("return [$('#scene').length,$('#settings').hidden,$('#pipette').disabled,$('#recent button')?.dataset.color].join(',')") == "6,false,false,#286E5B")
        #expect(try await js("""
            if (data.scenes.some(scene => scene.name.includes('拾色') || scene.svg.includes('拾色'))) return 'self reference'
            const secondary = new Set(['搜索提示', '卡片摘要', '卡片时间', '文章日期', '曲目编号', '图注', '页码'])
            for (let i = 0; i < data.scenes.length; i++) {
                openScene(i)
                const {scene, items, picks} = doc
                if (picks.length !== 5 || picks.some((p, j) => p.key !== scene.favorites[j])) return scene.name
                if (new Set(picks.map(p => p.color)).size !== 5) return 'palette ' + scene.name
                for (const image of doc.svg.querySelectorAll('image')) {
                    if (!image.getAttribute('href')?.startsWith('data:image/jpeg;base64,')) return 'offline image ' + scene.name
                }
                const text = items.filter(item => item.text)
                if (!text.length || text.some(item => !item.bg
                    || ratio(item.color, item.bg.color) < (secondary.has(item.label) ? 4.5 : 7))) return 'contrast ' + scene.name
            }
            openScene(0)
            return 'ok'
            """) == "ok")
        // task-126：切换窗口尺寸后，分别核对操作结果和实际渲染边界。
        for (width, height) in [(860, 600), (1280, 800)] {
            web.frame = NSRect(x: 0, y: 0, width: width, height: height)
            let sampleResult = try await js("""
                const original = selected().color, depth = doc.past.length
                const row = $('#samples').getBoundingClientRect()
                for (const edge of ['first', 'last']) {
                    const sample = $('#samples button:' + edge + '-child')
                    if (!sample) return 'missing sample'
                    sample.click()
                    sample.getAnimations().forEach(a => a.finish())
                    const box = sample.getBoundingClientRect()
                    const applied = sample.ariaPressed === 'true' && selected().color === sample.dataset.color
                        && doc.past.length === depth + 1
                    const enlarged = getComputedStyle(sample,'::after').content === 'none'
                        && box.width > sample.offsetWidth && box.left >= row.left - 1 && box.right <= row.right + 1
                    undo()
                    if (selected().color !== original || doc.past.length !== depth
                        || $('#samples button[aria-pressed=true]')) return 'undo ' + edge
                    if (!applied || !enlarged) return 'selected sample ' + edge
                }
                return 'ok'
                """)
            #expect(sampleResult == "ok", "参考色块 \(width)×\(height)")
            let layout = try await js("""
                const bounds = selector => $(selector).getBoundingClientRect()
                const card = bounds('#checkResult'), example = bounds('#samplesAB'), values = bounds('#measurements')
                if (innerWidth !== \(width) || innerHeight !== \(height)) return 'viewport ' + innerWidth + 'x' + innerHeight
                return card.width > 0 && Math.abs(example.width - values.width) < 1
                    && Math.abs(example.left - card.left) < 1 && Math.abs(values.right - card.right) < 1
                    && bounds('#ratio').right <= values.right ? 'ok' : 'columns ' + example.width + '/' + values.width
                """)
            #expect(layout == "ok", "单组对比度 \(width)×\(height)")
        }
        #expect(try await js("change('#B4AB92'); return selected().color") == "#B4AB92")
        #expect(try await js("await native('favorite',{color:selected().color}); return 'ok'") == "ok")
        #expect(shelf.favorites.first == ColorFormat.RGB(180, 171, 146))
        #expect(shelf.recent.first == shelf.favorites.first)
        studio.navigate(.contrast)
        #expect(studio.model.front == ColorFormat.parseHex("#213E30"))
        #expect(studio.model.back == ColorFormat.parseHex("#B4AB92"))
        studio.repairArtwork(StudioContrastPair(foreground: .init(0, 0, 0), background: .init(255, 255, 255)))
        #expect(try await js("return selected().color") == "#FFFFFF")
        #expect(try await js("undo();return selected().color") == "#B4AB92")
        studio.navigate(.image)
        studio.navigate(.palette)
        #expect(studio.workbench === web)
        #expect(try await js("return selected().color") == "#B4AB92")
        #expect(try await js("undo();return selected().color") == "#D3E2D4")
        #expect(try await js("agents.forEach(s=>s.enabled=false);updateServices();return [$('#import').disabled,$('#changeSource').disabled].join(',')") == "true,false")
        #expect(try await js("""
            const gradient = getComputedStyle($('.work')).backgroundImage
            return [gradient.includes('rgb(239, 238, 233)'), $('#goal').value].join(',')
            """) == "true,4.5")
        #expect(try await js("""
            choose(doc.items.find(i => i.key === 'title'))
            change('#869988')
            return String(!$('#proposal').hidden)
            """) == "true")
        #expect(try await js("""
            const title = doc.items.find(i => i.key === 'title')
            const colors = doc.items.map(i => i.color).join(',')
            const past = doc.past.length, css = cssText()
            startPreview()
            const rendered = title.parts[0].node.getAttribute(title.parts[0].prop)
            return [rendered === proposal.changes.find(c => c.item === title).color,
                ratio(rendered, pair(title).bg.color) >= 4.5,
                colors === doc.items.map(i => i.color).join(','), past === doc.past.length,
                css === cssText()].join(',')
            """) == "true,true,true,true,true")
        #expect(try await js("""
            const title = doc.items.find(i => i.key === 'title')
            stopPreview()
            return String(title.parts.every(p => p.node.getAttribute(p.prop) === '#869988'))
            """) == "true")
        #expect(try await js("""
            const bg = pair(selected()).bg.color, past = doc.past.length
            $('#fix').click()
            return [pair(selected()).value >= 4.5, pair(selected()).bg.color === bg,
                doc.past.length === past + 1].join(',')
            """) == "true,true,true")
        #expect(try await js("""
            undo()
            return String(selected().color === '#869988' && pair(selected()).value < 4.5)
            """) == "true")

        // The test target uses the standalone workbench. Load the same UI dictionaries
        // as the signed app and verify that switching languages leaves the artwork intact.
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("prototypes/studio-preview")
        let headerScript = try String(contentsOf: folder.appendingPathComponent("header.js"), encoding: .utf8)
        let headerCSS = try String(contentsOf: folder.appendingPathComponent("header.css"), encoding: .utf8)
        let encodedCSS = String(decoding: try JSONEncoder().encode(headerCSS), as: UTF8.self)
        #expect(try await js(headerScript + """

            const style = document.createElement('style')
            style.textContent = \(encodedCSS)
            document.head.append(style)
            for (const selector of ['.head', '.brand h1 span', '.left', '#bar', '#canvas', '.right']) {
                const area = $(selector)
                if (!isWindowDragTarget(area) || getComputedStyle(area).cursor !== 'default'
                    || getComputedStyle(area).webkitUserSelect !== 'none') return selector
            }
            for (const selector of ['#openPicker svg', '#settings', '#hex', '#scene', '#photo',
                                    '#stage svg', '#recent button', 'input[type=range]', '#compare']) {
                const control = $(selector)
                if (!control || isWindowDragTarget(control)) return selector
            }
            const hexStyle = getComputedStyle($('#hex'))
            if (hexStyle.cursor !== 'text' || hexStyle.webkitUserSelect !== 'text') return 'hex'
            $('#settingsPanel').showModal()
            const blocked = !isWindowDragTarget($('.head'))
            $('#settingsPanel').close()
            style.remove()
            return blocked ? 'ok' : 'modal'
            """) == "ok")
        let languageScripts = try ["workbench-en.js", "extras-en.js", "language.js"].map {
            try String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8)
        }.joined(separator: "\n")
        #expect(try await js(languageScripts + """

            const original = [cssText(), doc.svg.outerHTML, doc.selected, doc.past.length]
            const userLabel = document.createElement('span')
            userLabel.setAttribute('data-studio-user', '')
            userLabel.textContent = '设置'
            document.body.append(userLabel)
            setStudioLanguage('en')
            for (const scene of data.scenes) {
                for (const label of [scene.name, ...scene.layers.map(l => l.name)]) {
                    if (studioText(label) === label) return label
                }
            }
            if ($('#settings').textContent !== 'Settings' || $('#name').textContent !== 'Notes'
                || $('#goal').getAttribute('aria-label') !== 'Contrast target'
                || userLabel.textContent !== '设置') return 'English UI'
            if (studioText('已换色 2 处   ·   1100 × 825') !== '2 edits · 1100 × 825') return 'photo'
            $('#goal').value = '7'
            showContrast(selected())
            await new Promise(resolve => setTimeout(resolve, 0))
            if (!$('#goalPicker .standard').textContent.includes('Body AAA')) return 'live labels'
            setStudioLanguage('zh')
            if ($('#settings').textContent !== '设置' || $('#name').textContent !== '笔记应用'
                || !$('#goalPicker .standard').textContent.includes('正文 AAA')) return 'Chinese UI'
            return JSON.stringify(original) === JSON.stringify([cssText(), doc.svg.outerHTML, doc.selected, doc.past.length])
                ? 'ok' : 'edited artwork'
            """) == "ok")
    }
}
