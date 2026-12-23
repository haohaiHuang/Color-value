import Foundation
import Testing
@testable import ColorValue

@Suite("颜色格式互转")
struct ColorFormatTests {
    @Test("HEX 往返")
    func hexRoundTrip() {
        #expect(ColorFormat.hexString(ColorFormat.RGB(233, 233, 232)) == "#E9E9E8")
        #expect(ColorFormat.parseHex("#E9E9E8") == ColorFormat.RGB(233, 233, 232))
        #expect(ColorFormat.parseHex("E9E9E8") == ColorFormat.RGB(233, 233, 232))
        #expect(ColorFormat.parseHex("F00") == ColorFormat.RGB(255, 0, 0))
        #expect(ColorFormat.parseHex("#xyz") == nil)
        #expect(ColorFormat.parseHex("") == nil)
    }

    @Test("RGB 文本解析")
    func rgbParse() {
        #expect(ColorFormat.parseRGB("RGB 233, 233, 232") == ColorFormat.RGB(233, 233, 232))
        #expect(ColorFormat.parseRGB("233, 233, 232") == ColorFormat.RGB(233, 233, 232))
        #expect(ColorFormat.parseRGB("RGB 300, -5, 0") == nil)
        #expect(ColorFormat.parseRGB("RGB 1, 2") == nil)
        #expect(ColorFormat.rgbString(ColorFormat.RGB(1, 2, 3)) == "RGB 1, 2, 3")
    }

    @Test("HSL 文本解析")
    func hslParse() {
        #expect(ColorFormat.parseHSL("HSL 120, 100%, 50%") == ColorFormat.RGB(0, 255, 0))
        #expect(ColorFormat.parseHSL("120, 100, 50") == ColorFormat.RGB(0, 255, 0))
        #expect(ColorFormat.parseHSL("HSL 0, 0%, 100%") == ColorFormat.RGB(255, 255, 255))
        #expect(ColorFormat.parseHSL("HSL abc") == nil)
    }

    /// 灰色的饱和度必须是 0：曾经把亮度当饱和度返回，灰130 会变成 s=51%、往返后变红。
    @Test("灰色与黑白的饱和度为 0")
    func graySaturationIsZero() {
        #expect(ColorFormat.hsl(ColorFormat.RGB(130, 130, 130)) == ColorFormat.HSL(h: 0, s: 0, l: 51))
        #expect(ColorFormat.hsl(ColorFormat.RGB(35, 35, 35)) == ColorFormat.HSL(h: 0, s: 0, l: 14))
        #expect(ColorFormat.hsl(ColorFormat.RGB(0, 0, 0)) == ColorFormat.HSL(h: 0, s: 0, l: 0))
        #expect(ColorFormat.hsl(ColorFormat.RGB(255, 255, 255)) == ColorFormat.HSL(h: 0, s: 0, l: 100))
    }

    /// 交接稿 §2.2 / §4：HSV 往返与面板显示 / 复制文本格式。
    @Test("HSV 往返与显示 / 复制文本")
    func hsvAndDisplayText() {
        // rgb → hsv → rgb 往返保持不变。
        #expect(ColorFormat.rgb(ColorFormat.hsv(ColorFormat.RGB(10, 132, 255))) == ColorFormat.RGB(10, 132, 255))
        #expect(ColorFormat.rgb(ColorFormat.hsv(ColorFormat.RGB(130, 130, 130))) == ColorFormat.RGB(130, 130, 130))
        #expect(ColorFormat.rgb(ColorFormat.hsv(ColorFormat.RGB(255, 0, 127))) == ColorFormat.RGB(255, 0, 127))

        #expect(ColorFormat.hexString(ColorFormat.RGB(10, 132, 255)) == "#0A84FF")
        #expect(ColorFormat.valueRGB(ColorFormat.RGB(10, 132, 255)) == "10, 132, 255")
        #expect(ColorFormat.valueHSL(ColorFormat.RGB(10, 132, 255)) == "210, 100%, 52%")
        #expect(ColorFormat.degreeHSL(ColorFormat.RGB(10, 132, 255)) == "210°, 100%, 52%")
        #expect(ColorFormat.cssRGB(ColorFormat.RGB(10, 132, 255)) == "rgb(10, 132, 255)")
        #expect(ColorFormat.cssHSL(ColorFormat.RGB(10, 132, 255)) == "hsl(210, 100%, 52%)")
    }

    @Test("关键颜色的 HSL 输出")
    func knownHSL() {
        #expect(ColorFormat.hsl(ColorFormat.RGB(255, 0, 0)) == ColorFormat.HSL(h: 0, s: 100, l: 50))
        #expect(ColorFormat.hsl(ColorFormat.RGB(0, 255, 0)) == ColorFormat.HSL(h: 120, s: 100, l: 50))
        #expect(ColorFormat.rgb(ColorFormat.HSL(h: 0, s: 0, l: 50)) == ColorFormat.RGB(128, 128, 128))
    }

    /// v1.1 色值行 OKLCH：基准值由原型 `oklchOf` / `formatValue` 同式算出。
    @Test("OKLCH 显示与复制文本")
    func oklchText() {
        #expect(ColorFormat.valueOKLCH(ColorFormat.RGB(0x72, 0x03, 0x16)) == "oklch(35.1% 0.139 21.9)")
        #expect(ColorFormat.valueOKLCH(ColorFormat.RGB(0, 0, 0)) == "oklch(0.0% 0.000 0.0)")
        #expect(ColorFormat.valueOKLCH(ColorFormat.RGB(255, 255, 255)) == "oklch(100.0% 0.000 0.0)")
        #expect(ColorFormat.valueOKLCH(ColorFormat.RGB(0x0A, 0x84, 0xFF)) == "oklch(62.4% 0.206 255.5)")
        // 黑色 / 灰色 C≈0 时色相归 0（原型 C < 0.0001 分支）。
        #expect(ColorFormat.oklch(ColorFormat.RGB(130, 130, 130)).h == 0)
    }

    @Test("RGB -> HSL -> RGB 往返误差不超过 5")
    func roundTripTolerance() {
        var worst = 0
        for r in stride(from: 0, through: 255, by: 5) {
            for g in stride(from: 0, through: 255, by: 5) {
                for b in stride(from: 0, through: 255, by: 5) {
                    let src = ColorFormat.RGB(r, g, b)
                    let back = ColorFormat.rgb(ColorFormat.hsl(src))
                    let delta = max(abs(back.r - r), abs(back.g - g), abs(back.b - b))
                    worst = max(worst, delta)
                }
            }
        }
        // h/s/l 都按整数取整，0.5% 的取整误差折回 RGB 最多约 4。
        #expect(worst <= 5, "最坏误差 \(worst)")
    }

    @Test("SwiftUI / NSColor 输出带参数名且三位小数，可直接编译")
    func swiftUIAndNSColorStrings() {
        let pick = ColorFormat.RGB(0x72, 0x03, 0x16)
        #expect(ColorFormat.swiftUIString(pick) == "Color(red: 0.447, green: 0.012, blue: 0.086)")
        #expect(ColorFormat.copyString("swiftui", pick) == "Color(red: 0.447, green: 0.012, blue: 0.086)")
        #expect(ColorFormat.valueString("nscolor", pick) == "srgbRed: 0.447, green: 0.012, blue: 0.086")
        #expect(ColorFormat.copyString("nscolor", pick)
            == "NSColor(srgbRed: 0.447, green: 0.012, blue: 0.086, alpha: 1)")
        // 边界：零分量 / 全白
        let black = ColorFormat.RGB(0, 0, 0)
        #expect(ColorFormat.swiftUIString(black) == "Color(red: 0.000, green: 0.000, blue: 0.000)")
        let white = ColorFormat.RGB(255, 255, 255)
        #expect(ColorFormat.copyString("nscolor", white)
            == "NSColor(srgbRed: 1.000, green: 1.000, blue: 1.000, alpha: 1)")
    }

    @Test("审计 05：无彩色保留用户所选色相，右端 359.99° 不跳回，外部换色相才回落")
    func huePreservation() {
        let white = ColorFormat.RGB(255, 255, 255)
        let black = ColorFormat.RGB(0, 0, 0)
        let grey = ColorFormat.RGB(128, 128, 128)
        // 白 / 灰 / 黑：记住蓝色 240°，再拉饱和度得到蓝而不是红
        for achromatic in [white, black, grey] {
            let hue = ColorFormat.resolvedHue(for: achromatic, pending: 240)
            #expect(hue == 240, "\(achromatic) 应保留 240°")
            var probe = ColorFormat.hsv(achromatic)
            probe.hue = hue
            probe.sat = 0.5
            probe.val = 1
            let result = ColorFormat.rgb(probe)
            #expect(result.b > result.r, "白/灰/黑选蓝后拉饱和应偏蓝，实得 \(result)")
        }
        // 拖到最右 359.99° 量化成纯红：指示器不跳回 0°
        let red = ColorFormat.RGB(255, 0, 0)
        #expect(ColorFormat.resolvedHue(for: red, pending: 359.99) == 359.99)
        // 外部换成绿色：旧候选 240° 复现不出绿色 → 回落实际色相 120°
        let green = ColorFormat.RGB(0, 255, 0)
        #expect(abs(ColorFormat.resolvedHue(for: green, pending: 240) - 120) < 0.001)
        // 无候选时即 RGB 反算（白 → 0）
        #expect(ColorFormat.resolvedHue(for: white, pending: nil) == 0)
    }

    @Test("HSB / Android 显示与复制值")
    func hsbAndAndroid() {
        let pick = ColorFormat.RGB(0x72, 0x03, 0x16)
        #expect(ColorFormat.valueHSB(pick) == "350°, 97%, 45%")
        #expect(ColorFormat.copyString("hsb", pick) == "hsb(350, 97%, 45%)")
        #expect(ColorFormat.valueString("android", pick) == "0xFF720316")
        #expect(ColorFormat.copyString("android", pick) == "0xFF720316")
    }

    @Test("所有通道值的 HEX、Android 与往返解析一致，越界输入先限幅")
    func byteFormatting() throws {
        for i in [-1, Int.min] + Array(0...255) + [256, Int.max] {
            let c = ColorFormat.RGB(i, 255 - (i & 255), (i &* 73) & 255)
            let expected = String(format: "%02X%02X%02X", min(255, max(0, i)), c.g, c.b)
            let hex = ColorFormat.hexString(c)
            try #require(hex == "#" + expected)
            try #require(ColorFormat.parseHex(hex) == c)
            try #require(ColorFormat.androidString(c) == "0xFF" + expected)
        }
    }
}
