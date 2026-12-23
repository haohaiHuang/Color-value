import Foundation
import Testing
@testable import ColorValue

@Suite("WCAG 对比度")
struct ContrastTests {
    private let black = ColorFormat.RGB(0, 0, 0)
    private let white = ColorFormat.RGB(255, 255, 255)

    @Test("黑白为最大值 21，同色为 1")
    func extremes() {
        #expect(Contrast.ratio(black, white) == 21)
        #expect(Contrast.ratio(white, black) == 21)
        #expect(Contrast.ratio(white, white) == 1)
        #expect(Contrast.ratio(black, black) == 1)
    }

    @Test("任意灰阶及常见色块的文字和读数达到 AAA")
    func swatchReadouts() {
        let samples = [
            black, white,
            ColorFormat.RGB(0x77, 0x77, 0x77),
            ColorFormat.RGB(0x8E, 0x8E, 0x93),
            ColorFormat.RGB(255, 0, 0), ColorFormat.RGB(0, 255, 0),
            ColorFormat.RGB(0, 0, 255), ColorFormat.RGB(255, 255, 0),
            ColorFormat.RGB(0, 255, 255), ColorFormat.RGB(255, 0, 255)
        ] + (0...255).map { ColorFormat.RGB($0, $0, $0) }

        for color in samples {
            let readout = PanelToken.swatchReadout(color)
            #expect(Contrast.ratio(readout.foreground, readout.backing ?? color) >= Contrast.normalAAA)
            #expect(readout.foreground == black || readout.foreground == white)
            #expect(readout.backing != nil ? Contrast.ratio(readout.foreground, color) < Contrast.normalAAA : true)
            let label = PanelToken.swatchReadout(color, minimum: Contrast.normalAA)
            #expect(Contrast.ratio(label.foreground, label.backing ?? color) >= Contrast.normalAA)
            #expect(label.backing == nil)
        }
        #expect(PanelToken.swatchReadout(black).backing == nil)
        #expect(PanelToken.swatchReadout(white).backing == nil)
        #expect(PanelToken.swatchReadout(ColorFormat.RGB(0x77, 0x77, 0x77)).backing != nil)
        #expect(PanelToken.swatchReadout(ColorFormat.RGB(0x8E, 0x8E, 0x93)).backing != nil)
    }

    @Test("与前后顺序无关")
    func orderIndependent() {
        let a = ColorFormat.RGB(30, 60, 90)
        let b = ColorFormat.RGB(240, 200, 120)
        #expect(Contrast.ratio(a, b) == Contrast.ratio(b, a))
    }

    @Test("已知配色的判定")
    func knownPairs() {
        // 黄底黑字是最经典的高对比组合。
        let yellow = ColorFormat.RGB(255, 255, 0)
        let onYellow = Contrast.evaluate(fg: black, bg: yellow)
        #expect(onYellow.normalAAA)
        #expect(onYellow.largeAAA)

        // 白底黄字几乎不可读。
        let onWhite = Contrast.evaluate(fg: yellow, bg: white)
        #expect(!onWhite.normalAA)
        #expect(!onWhite.largeAA)

        // 白底纯蓝：8.59，AA 与 AAA 都过。
        let blue = ColorFormat.RGB(0, 0, 255)
        let onBlue = Contrast.evaluate(fg: blue, bg: white)
        #expect(onBlue.normalAA)
        #expect(onBlue.normalAAA)

        // 白底纯青 1.37，连大字号 AA 都过不了——这是 WCAG 里真正常见的失败色。
        let cyan = ColorFormat.RGB(0, 255, 255)
        let onCyan = Contrast.evaluate(fg: cyan, bg: white)
        #expect(!onCyan.normalAA)
        #expect(!onCyan.largeAA)

        // 白底纯红 4.00：不过 AA，但过大字号 AA（3.0）。
        let red = ColorFormat.RGB(255, 0, 0)
        let onRed = Contrast.evaluate(fg: red, bg: white)
        #expect(!onRed.normalAA)
        #expect(onRed.largeAA)
        #expect(!onRed.largeAAA)

        // 白底纯绿 1.37，比红还低。
        let green = ColorFormat.RGB(0, 255, 0)
        let onGreen = Contrast.evaluate(fg: green, bg: white)
        #expect(!onGreen.normalAA)
        #expect(!onGreen.largeAA)
    }

    @Test("显示比值与四档评价文案（交接稿 §5.5）")
    func ratioTextAndVerdicts() {
        let gray76 = ColorFormat.RGB(0x76, 0x76, 0x76)
        let gray7F = ColorFormat.RGB(0x7F, 0x7F, 0x7F)
        let gray99 = ColorFormat.RGB(0x99, 0x99, 0x99)

        // 显示用比值：向下截断两位小数；整数不带小数。
        #expect(Contrast.ratioText(Contrast.evaluate(fg: black, bg: white)) == "21:1")
        #expect(Contrast.ratioText(Contrast.evaluate(fg: white, bg: gray76)) == "4.54:1")

        // 四档评价按原始比值（非截断值）判定。
        #expect(Contrast.verdictText(Contrast.evaluate(fg: black, bg: white)).hasPrefix("WCAG 评价：达到 AAA"))
        #expect(Contrast.verdictText(Contrast.evaluate(fg: white, bg: gray76)).hasPrefix("WCAG 评价：通过 AA"))
        #expect(Contrast.verdictText(Contrast.evaluate(fg: white, bg: gray7F)).hasPrefix("WCAG 评价：未达 AA"))
        #expect(Contrast.verdictText(Contrast.evaluate(fg: white, bg: gray99)).hasPrefix("WCAG 评价：未通过"))
    }

    @Test("阈值边界按 WCAG 取值")
    func thresholds() {
        #expect(Contrast.normalAA == 4.5)
        #expect(Contrast.normalAAA == 7.0)
        #expect(Contrast.largeAA == 3.0)
        #expect(Contrast.largeAAA == 4.5)
        // 大字号的 AAA 阈值与正常字号的 AA 相同。
        #expect(Contrast.largeAAA == Contrast.normalAA)
    }

    @Test("四个判定与比值自洽")
    func verdictsMatchRatio() {
        for (fg, bg) in [(black, white), (white, white), (ColorFormat.RGB(255, 255, 0), white)] {
            let value = Contrast.ratio(fg, bg)
            let r = Contrast.evaluate(fg: fg, bg: bg)
            #expect(r.normalAA == (value >= Contrast.normalAA))
            #expect(r.normalAAA == (value >= Contrast.normalAAA))
            #expect(r.largeAA == (value >= Contrast.largeAA))
            #expect(r.largeAAA == (value >= Contrast.largeAAA))
        }
    }

    @Test("比值保留两位小数")
    func roundedRatio() {
        let r = Contrast.evaluate(fg: ColorFormat.RGB(120, 130, 140), bg: white)
        #expect((r.ratio * 100).rounded() == r.ratio * 100)
        #expect(r.ratio >= 1 && r.ratio <= 21)
    }

    @Test("8 位 sRGB 与 WCAG 公式逐通道一致，换序不改变判级")
    func sRGBChannels() throws {
        func linear(_ value: Int) -> Double {
            let u = Double(value) / 255
            return u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4)
        }
        for i in 0...255 {
            let a = ColorFormat.RGB(i, 255 - i, (i * 73) % 256)
            let b = ColorFormat.RGB(a.g, a.b, a.r)
            let y = 0.2126 * linear(a.r) + 0.7152 * linear(a.g) + 0.0722 * linear(a.b)
            try #require(Contrast.relativeLuminance(a) == y)
            try #require(Contrast.evaluate(fg: a, bg: b) == Contrast.evaluate(fg: b, bg: a))
            try #require(Contrast.ratio(a, a) == 1)
        }
    }
}
