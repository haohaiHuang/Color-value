import Testing
@testable import ColorValue

@Suite("Studio 色值与对比修复")
struct StudioColorTests {
    private typealias RGB = ColorFormat.RGB
    private let white = RGB(255, 255, 255)
    private let black = RGB(0, 0, 0)
    private let gray = RGB(153, 153, 153)

    @Test("HEX、RGB、HSL、OKLCH 输出可以无损带回 Studio")
    func roundTrips() {
        let colors = [
            RGB(0, 0, 0), RGB(255, 255, 255), RGB(255, 0, 0), RGB(0, 255, 0),
            RGB(0, 0, 255), RGB(255, 255, 0), RGB(0, 255, 255), RGB(255, 0, 255),
            RGB(114, 3, 22), RGB(1, 2, 3), RGB(254, 255, 253), RGB(153, 153, 153),
            RGB(31, 175, 224), RGB(240, 127, 3),
        ]
        for color in colors {
            let mapping = StudioColor.map(StudioColor.OKLCH(color))
            #expect(mapping.rgb == color)
            #expect(mapping.isInGamut)
            for key in ["hex", "rgb", "hsl", "oklch"] {
                let text = StudioColor.copyString(key, color)
                #expect(StudioColor.parse(text) == color, "\(text) should reproduce \(color)")
            }
        }
    }

    @Test("接受 CSS 声明、回退值、角度、百分比和 Display P3")
    func cssInputs() {
        #expect(StudioColor.parse(" #aBc\n") == RGB(170, 187, 204))
        #expect(StudioColor.parse("RGB 6, 12, 24") == RGB(6, 12, 24))
        #expect(StudioColor.parse("hsl(0.5turn 100% 50%)") == RGB(0, 255, 255))
        #expect(StudioColor.parse("hsl(-120deg 100% 50%)") == RGB(0, 0, 255))
        #expect(StudioColor.parse("hsl(200grad, 100%, 50%)") == RGB(0, 255, 255))
        #expect(StudioColor.parse("rgb(100% 50% 0% / 100%)") == RGB(255, 128, 0))
        #expect(StudioColor.parse("rgba(0, 0, 0, 1)") == black)
        #expect(StudioColor.parse("--title: rgb(100%, 50%, 0%);") == RGB(255, 128, 0))
        #expect(StudioColor.parse("--title: var(--ink, #feed99);") == RGB(254, 237, 153))
        #expect(StudioColor.parse("color(display-p3 1 0 0)") == RGB(255, 0, 0))
        #expect(StudioColor.parse("color(display-p3 0.5 0.5 0.5)") == RGB(128, 128, 128))
        #expect(StudioColor.parse("color(display-p3 0.6 0.4 0.2)") == RGB(162, 99, 38))
    }

    @Test("拒绝非法语法、非有限值、溢出与半透明色")
    func invalidInputs() {
        for text in [
            "", "#ffff", "#ZZZZZZ", "rgb(1,,3)", "rgb(1 2 3 / )", "rgb(1, 2, 3 / 1)",
            "rgb(nan 0 0)", "rgb(0 256 0)", "rgb(0 -1 0)", "rgb(0 0 1e999)",
            "hsl(0 101% 0%)", "hsl(0 50% -1%)", "hsl(infdeg 0% 0%)",
            "oklch(110% 0 0)", "oklch(50% -0.2 0)", "oklch(0.5 infinity 90)",
            "rgb(0 0 0 / 0.5)", "rgba(0,0,0,50%)", "color(display-p3 1 0 0 / 50%)",
            "--name;", "--a: red;", "var(--ink)", "var(ink, #FFF)", "color(srgb 1 1 1)",
        ] {
            #expect(StudioColor.parse(text) == nil, "\(text) must be rejected")
        }
    }

    @Test("色域映射保留可达色，安全处理高色度和超大色相")
    func gamut() {
        let requested = StudioColor.OKLCH(0.7, 0.4, 40)
        let mapped = StudioColor.map(requested)
        #expect(!mapped.isInGamut)
        let actual = StudioColor.OKLCH(mapped.rgb)
        #expect(abs(actual.lightness - requested.lightness) < 0.002)
        #expect(abs(actual.hue - requested.hue) < 0.6)
        #expect(actual.chroma < requested.chroma)
        #expect(StudioColor.parse("oklch(70% 1e300 40)") == mapped.rgb)
        #expect(StudioColor.parse("oklch(70% 100% 40)") == mapped.rgb)
        if case .oklch(let input) = StudioColor.parseInput("--accent: oklch(70% 0.4 40);") {
            #expect(input == requested)
        } else {
            Issue.record("A pasted OKLCH value must retain its requested editing coordinates")
        }
        #expect(StudioColor.parse("oklch(70% 0.4 1e300turn)") == StudioColor.parse("oklch(70% 0.4 0)"))
        #expect(StudioColor.parse("oklch(100% 0.4 229)") == white)
        #expect(StudioColor.parse("oklch(0% 0.4 120)") == black)
    }

    @Test("白底 #999 修复至 4.5，保留背景和可用的最浅灰")
    func fixGrayOnWhite() {
        let initial = StudioContrastPair(foreground: gray, background: white)
        let result = StudioContrastRepair.suggest(initial, target: 4.5, adjusting: .foreground)
        guard case .suggestion(let fixed) = result else {
            Issue.record("Expected a foreground suggestion, got \(result)")
            return
        }
        #expect(fixed.foreground == RGB(118, 118, 118))
        #expect(fixed.background == white)
        #expect(fixed.ratio >= 4.5)
        #expect(Contrast.ratio(RGB(119, 119, 119), white) < 4.5)
    }

    @Test("固定前景与双向调整能实际达标，选择更近的调色组合")
    func lockAndAdjustBoth() {
        let initial = StudioContrastPair(foreground: gray, background: gray)
        let oneSide = StudioContrastRepair.suggest(initial, target: 4.5, adjusting: .background)
        let bothSides = StudioContrastRepair.suggest(initial, target: 4.5, adjusting: .both)
        guard case .suggestion(let backgroundOnly) = oneSide,
              case .suggestion(let both) = bothSides
        else {
            Issue.record("Expected both repair strategies to return suggestions")
            return
        }
        #expect(backgroundOnly.foreground == gray)
        #expect(backgroundOnly.background != gray)
        #expect(backgroundOnly.ratio >= 4.5)
        #expect(both.foreground != gray)
        #expect(both.background != gray)
        #expect(both.ratio >= 4.5)

        let original = StudioColor.OKLCH(gray)
        func cost(_ pair: StudioContrastPair) -> Double {
            original.distanceSquared(to: .init(pair.foreground)) + original.distanceSquared(to: .init(pair.background))
        }
        #expect(cost(both) < cost(backgroundOnly))
    }

    @Test("不可达与已经达标有不同的状态")
    func noSolutionAndPass() {
        let mid = RGB(117, 117, 117)
        let equal = StudioContrastPair(foreground: mid, background: mid)
        #expect(StudioContrastRepair.suggest(equal, target: 7, adjusting: .foreground) == .unavailable)
        #expect(StudioContrastRepair.suggest(equal, target: 7, adjusting: .background) == .unavailable)
        #expect(StudioContrastRepair.suggest(equal, target: 22, adjusting: .both) == .unavailable)
        #expect(StudioContrastRepair.suggest(equal, target: .infinity, adjusting: .both) == .unavailable)
        let passed = StudioContrastPair(foreground: black, background: white)
        #expect(StudioContrastRepair.suggest(passed, target: 21, adjusting: .both) == .passes)
        #expect(StudioContrastRepair.suggest(equal, target: 21, adjusting: .both)
                == .suggestion(StudioContrastPair(foreground: black, background: white)))
    }

    @Test("按原始比值判断，显示截断与四舍五入均不影响通过判定")
    func fullPrecision() {
        let nearAA = StudioContrastPair(foreground: RGB(119, 119, 119), background: white)
        #expect(nearAA.ratio < 4.5)
        #expect((nearAA.ratio * 10).rounded() / 10 == 4.5)
        if case .suggestion(let repaired) = StudioContrastRepair.suggest(nearAA, target: 4.5, adjusting: .foreground) {
            #expect(repaired.ratio >= 4.5)
        } else {
            Issue.record("A rounded display must not suppress the repair")
        }

        let aboveAA = StudioContrastPair(foreground: RGB(118, 118, 118), background: white)
        let displayed = Contrast.evaluate(fg: aboveAA.foreground, bg: aboveAA.background).ratio
        #expect(aboveAA.ratio > displayed)
        let threshold = (aboveAA.ratio + displayed) / 2
        #expect(StudioContrastRepair.suggest(aboveAA, target: threshold, adjusting: .foreground) == .passes)
    }

    @Test("中文和英文常用描述改变对应的 OKLCH 分量")
    func tuningWords() throws {
        let source = StudioColor.OKLCH(0.6, 0.12, 145)
        for (word, english) in [
            ("柔和一点", "a little softer"),
            ("加深", "darker"),
            ("提亮", "brighter"),
            ("鲜艳一些", "more saturated"),
            ("暖一点", "slightly warmer"),
            ("偏冷", "cooler"),
        ] {
            #expect(StudioTuning.preview(word, from: source) == StudioTuning.preview(english, from: source))
        }

        let soft = try tuningProposal("柔和一点", from: source)
        #expect(soft.value.chroma < source.chroma)
        #expect(soft.value.lightness == source.lightness)
        #expect(soft.value.hue == source.hue)
        let dark = try tuningProposal("darker", from: source)
        let bright = try tuningProposal("提亮", from: source)
        #expect(dark.value.lightness < source.lightness)
        #expect(bright.value.lightness > source.lightness)
        let vivid = try tuningProposal("vivid", from: source)
        #expect(vivid.value.chroma > source.chroma)
        let warm = try tuningProposal("暖一点", from: source)
        let cool = try tuningProposal("cooler", from: source)
        #expect(warm.value.hue < source.hue)
        #expect(cool.value.hue > source.hue)
    }

    @Test("组合描述采用未截断比值达到白底 AA 和黑底 AAA")
    func tuningWithContrast() throws {
        let gray119 = RGB(119, 119, 119)
        let rawBefore = Contrast.ratio(gray119, white)
        #expect(rawBefore < Contrast.normalAA)
        #expect((rawBefore * 10).rounded() / 10 == Contrast.normalAA)
        let aa = try tuningProposal("柔和一点，适合白底正文", from: .init(gray119))
        let aaComparison = try #require(aa.comparison)
        #expect(aaComparison.background == white)
        #expect(aaComparison.target == Contrast.normalAA)
        #expect(aaComparison.ratio == Contrast.ratio(aa.color, white))
        #expect(aaComparison.ratio >= Contrast.normalAA)
        #expect(aa.color == RGB(118, 118, 118))

        let source = StudioColor.OKLCH(RGB(36, 90, 130))
        let aaa = try tuningProposal("softer, black background, body text, AAA", from: source)
        let aaaComparison = try #require(aaa.comparison)
        #expect(aaaComparison.background == black)
        #expect(aaaComparison.target == Contrast.normalAAA)
        #expect(aaaComparison.ratio == Contrast.ratio(aaa.color, black))
        #expect(aaaComparison.ratio >= Contrast.normalAAA)
        #expect(aaa.value.chroma < source.chroma)
    }

    @Test("空白、未知、矛盾或缺失背景的输入不会提供调色候选")
    func tuningRejectsUnknown() {
        let source = StudioColor.OKLCH(RGB(35, 179, 202))
        #expect(StudioTuning.preview("  \n  ", from: source) == .empty)
        #expect(StudioTuning.preview("像电影一样", from: source) == .unknown)
        #expect(StudioTuning.preview("softer and turn it green", from: source) == .unknown)
        #expect(StudioTuning.preview("不要加深", from: source) == .unknown)
        #expect(StudioTuning.preview("暖一点，冷一点", from: source) == .conflicting)
        #expect(StudioTuning.preview("柔和，正文 AAA", from: source) == .needsBackground)
    }

    @Test("纯黑与纯白的调色和对比修复都保持在可用范围内")
    func tuningExtremes() throws {
        let blackDarkened = try tuningProposal("加深", from: .init(black))
        let whiteBrightened = try tuningProposal("brighter", from: .init(white))
        #expect(blackDarkened.color == black)
        #expect(whiteBrightened.color == white)
        let givesWhiteText = try tuningProposal("适合黑底正文 AAA", from: .init(black))
        let givesDarkText = try tuningProposal("on white, body text AAA", from: .init(white))
        #expect(givesWhiteText.comparison?.background == black)
        #expect(givesDarkText.comparison?.background == white)
        #expect(Contrast.ratio(givesWhiteText.color, black) >= Contrast.normalAAA)
        #expect(Contrast.ratio(givesDarkText.color, white) >= Contrast.normalAAA)
    }

    private func tuningProposal(_ text: String, from source: StudioColor.OKLCH) throws -> StudioTuning.Proposal {
        let result = StudioTuning.preview(text, from: source)
        guard case .proposal(let proposal) = result else {
            throw TuningTestError.missingProposal(result)
        }
        return proposal
    }

    private enum TuningTestError: Error {
        case missingProposal(StudioTuning.Result)
    }
}
