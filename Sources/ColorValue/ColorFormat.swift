import Foundation

/// HEX / RGB / HSL 三种表示的互转与文本解析。
/// 面板上三个输入框共用同一个颜色源，任何一个改了，其余两个跟着变。
enum ColorFormat {
    /// 0...255 的整数分量。
    struct RGB: Equatable, Hashable {
        let r: Int
        let g: Int
        let b: Int

        init(_ r: Int, _ g: Int, _ b: Int) {
            self.r = ColorFormat.clamp(r, 0, 255)
            self.g = ColorFormat.clamp(g, 0, 255)
            self.b = ColorFormat.clamp(b, 0, 255)
        }
    }

    /// h 为角度 0...360，s / l 为百分比 0...100。
    struct HSL: Equatable {
        var h: Int
        var s: Int
        var l: Int
    }

    private static func clamp(_ v: Int, _ lo: Int, _ hi: Int) -> Int {
        min(max(v, lo), hi)
    }

    // MARK: - RGB -> 文本

    private static let digits = Array("0123456789ABCDEF".utf8)

    static func hexString(_ c: RGB) -> String {
        String(decoding: [35, digits[c.r >> 4], digits[c.r & 15],
                              digits[c.g >> 4], digits[c.g & 15],
                              digits[c.b >> 4], digits[c.b & 15]], as: UTF8.self)
    }

    static func rgbString(_ c: RGB) -> String {
        "RGB \(c.r), \(c.g), \(c.b)"
    }

    // MARK: - 文本 -> RGB

    /// 接受 `#RRGGBB`、`RRGGBB` 与三位简写 `RGB`。
    static func parseHex(_ s: String) -> RGB? {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("#") { t.removeFirst() }
        guard t.count == 3 || t.count == 6, t.allSatisfy(\.isHexDigit) else { return nil }
        if t.count == 3 { t = t.map { "\($0)\($0)" }.joined() }
        guard let v = UInt32(t, radix: 16) else { return nil }
        return RGB(Int((v >> 16) & 0xFF), Int((v >> 8) & 0xFF), Int(v & 0xFF))
    }

    /// 接受 `RGB 233, 233, 232` 与裸的 `233, 233, 232`，逗号或空格分隔。
    static func parseRGB(_ s: String) -> RGB? {
        let stripped = s.replacingOccurrences(of: "RGB", with: "", options: [.caseInsensitive])
        return parseTriple(stripped, percent: false).map { RGB($0[0], $0[1], $0[2]) }
    }

    /// 接受 `HSL 120, 50%, 60%` 与裸的 `120, 50, 60`。
    static func parseHSL(_ s: String) -> RGB? {
        let stripped = s.replacingOccurrences(of: "HSL", with: "", options: [.caseInsensitive])
        guard let parts = parseTriple(stripped, percent: true) else { return nil }
        return rgb(HSL(h: parts[0] % 360, s: parts[1], l: parts[2]))
    }

    /// 从文本里取三个整数。percent 为 true 时允许可选的 `%` 后缀。
    private static func parseTriple(_ s: String, percent: Bool) -> [Int]? {
        let pieces = s.split { $0 == "," || $0 == "，" || $0 == " " || $0 == "\t" }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard pieces.count == 3 else { return nil }
        var values: [Int] = []
        for piece in pieces {
            var text = piece
            if percent, text.hasSuffix("%") { text.removeLast() }
            // 非百分比位不接受 %，百分比位也只接受一个 %，且不能出现在中间。
            if !percent, text.contains("%") { return nil }
            guard text.rangeOfCharacter(from: .decimalDigits.inverted) == nil,
                  let n = Int(text)
            else { return nil }
            values.append(n)
        }
        return values
    }

    // MARK: - HSV（调色器内部表示：hue 角度 0...360，sat / val 0...1）

    struct HSV: Equatable {
        var hue: Double
        var sat: Double
        var val: Double
    }

    static func hsv(_ color: RGB) -> HSV {
        let red = Double(color.r) / 255
        let green = Double(color.g) / 255
        let blue = Double(color.b) / 255
        let highest = max(red, green, blue)
        let lowest = min(red, green, blue)
        let delta = highest - lowest
        var hue = 0.0
        if delta != 0 {
            if highest == red {
                hue = 60 * ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
            } else if highest == green {
                hue = 60 * ((blue - red) / delta + 2)
            } else {
                hue = 60 * ((red - green) / delta + 4)
            }
        }
        if hue < 0 { hue += 360 }
        return HSV(hue: hue, sat: highest == 0 ? 0 : delta / highest, val: highest)
    }

    /// 调色器色相保持（审计 05）：候选色相 `pending` 在当前 RGB 上仍能复现同一颜色时沿用
    /// （白 / 灰 / 黑色相信息已丢失、拖到 359.99° 量化成纯红），否则回落到 RGB 反算的色相
    /// （外部采样 / 切预设等真正换了色相的颜色）。
    static func resolvedHue(for color: RGB, pending: Double?) -> Double {
        let current = hsv(color)
        guard let pending else { return current.hue }
        let probe = HSV(hue: pending, sat: current.sat, val: current.val)
        return rgb(probe) == color ? pending : current.hue
    }

    static func rgb(_ color: HSV) -> RGB {
        let chroma = color.val * color.sat
        let huePrime = color.hue.truncatingRemainder(dividingBy: 360) / 60
        let xTerm = chroma * (1 - abs(huePrime.truncatingRemainder(dividingBy: 2) - 1))
        let shift = color.val - chroma
        var red = 0.0, green = 0.0, blue = 0.0
        if huePrime < 1 { red = chroma; green = xTerm }
        else if huePrime < 2 { red = xTerm; green = chroma }
        else if huePrime < 3 { green = chroma; blue = xTerm }
        else if huePrime < 4 { green = xTerm; blue = chroma }
        else if huePrime < 5 { red = xTerm; blue = chroma }
        else { red = chroma; blue = xTerm }
        return RGB(
            Int(((red + shift) * 255).rounded()),
            Int(((green + shift) * 255).rounded()),
            Int(((blue + shift) * 255).rounded())
        )
    }

    // MARK: - 面板显示与复制文本（交接稿 §3/§4）

    /// 数值栏显示：`10, 132, 255`（无前缀）。
    static func valueRGB(_ color: RGB) -> String {
        "\(color.r), \(color.g), \(color.b)"
    }

    /// 数值栏显示：`210, 100%, 52%`（无前缀）。
    static func valueHSL(_ color: RGB) -> String {
        let value = hsl(color)
        return "\(value.h), \(value.s)%, \(value.l)%"
    }

    /// 实时预览 HSL 标签：`210°, 100%, 52%`。
    static func degreeHSL(_ color: RGB) -> String {
        let value = hsl(color)
        return "\(value.h)°, \(value.s)%, \(value.l)%"
    }

    /// 复制到剪贴板：`rgb(10, 132, 255)`。
    static func cssRGB(_ color: RGB) -> String {
        "rgb(\(color.r), \(color.g), \(color.b))"
    }

    /// 复制到剪贴板：`hsl(210, 100%, 52%)`。
    static func cssHSL(_ color: RGB) -> String {
        let value = hsl(color)
        return "hsl(\(value.h), \(value.s)%, \(value.l)%)"
    }

    // MARK: - 8 格式（task-32 S8：主面板色值行 + 设置示例）

    /// 格式名（不翻译，copy-zh-en `settings.format.*`；走 L10n 保表行接入，
    /// 中文态回退原样、英文态查表 identity）。
    static func formatName(_ key: String) -> String {
        let name: String
        switch key {
        case "hex": name = "HEX"
        case "rgb": name = "RGB"
        case "hsl": name = "HSL"
        case "hsb": name = "HSB"
        case "oklch": name = "OKLCH"
        case "swiftui": name = "SwiftUI"
        case "nscolor": name = "NSColor"
        case "android": name = "Android"
        default: name = key
        }
        return L10n.tr(name)
    }

    /// 设置行用途说明（真机反馈：示例数值没意义 → 改成「是什么、用在哪」的简短场景说明）。
    static func formatHint(_ key: String) -> String {
        let zh: String
        switch key {
        case "hex": zh = "网页与设计稿通用"
        case "rgb": zh = "屏幕显示与前端样式"
        case "hsl": zh = "调色与色相调整"
        case "hsb": zh = "设计软件取色"
        case "oklch": zh = "现代 CSS 感知色空间"
        case "swiftui": zh = "SwiftUI 代码直接使用"
        case "nscolor": zh = "AppKit / UIKit 原生色值"
        case "android": zh = "Android 资源色值"
        default: zh = ""
        }
        return L10n.tr(zh)
    }

    /// 设置行示例（原型 `formatValue().show`，同一 `pick`，可直接入示例列）。
    static func valueString(_ key: String, _ color: RGB) -> String {
        switch key {
        case "hex": ColorFormat.hexString(color)
        case "rgb": valueRGB(color)
        case "hsl": valueHSL(color)
        case "hsb": valueHSB(color)
        case "oklch": valueOKLCH(color)
        case "swiftui": swiftUIString(color)
        case "nscolor": nsColorString(color)
        case "android": androidString(color)
        default: ""
        }
    }

    /// 行内 / 复制到剪贴板（原型 `formatValue().copy`）。
    static func copyString(_ key: String, _ color: RGB) -> String {
        switch key {
        case "hex": ColorFormat.hexString(color)
        case "rgb": cssRGB(color)
        case "hsl": cssHSL(color)
        case "hsb": cssHSB(color)
        case "oklch": valueOKLCH(color)
        case "swiftui": swiftUIString(color)
        case "nscolor": nsColorFullString(color)
        case "android": androidString(color)
        default: ""
        }
    }

    // MARK: HSB（原型 rgbToHsv）

    static func hsb(_ color: RGB) -> (h: Int, s: Int, v: Int) {
        let red = Double(color.r) / 255
        let green = Double(color.g) / 255
        let blue = Double(color.b) / 255
        let maxChannel = max(red, green, blue)
        let minChannel = min(red, green, blue)
        let delta = maxChannel - minChannel
        let hue: Double
        if delta < 0.000001 {
            hue = 0
        } else if maxChannel == red {
            hue = ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
        } else if maxChannel == green {
            hue = (blue - red) / delta + 2
        } else {
            hue = (red - green) / delta + 4
        }
        var hueDegrees = hue * 60
        if hueDegrees < 0 { hueDegrees += 360 }
        let saturation = maxChannel == 0 ? 0 : delta / maxChannel
        return (
            h: Int(hueDegrees.rounded()),
            s: Int((saturation * 100).rounded()),
            v: Int((maxChannel * 100).rounded())
        )
    }

    /// 设置 / 色值行显示：`210°, 100%, 52%`（无前缀）。
    static func valueHSB(_ color: RGB) -> String {
        let value = hsb(color)
        return "\(value.h)°, \(value.s)%, \(value.v)%"
    }

    /// 复制到剪贴板：`hsb(210, 100%, 52%)`。
    static func cssHSB(_ color: RGB) -> String {
        let value = hsb(color)
        return "hsb(\(value.h), \(value.s)%, \(value.v)%)"
    }

    // MARK: SwiftUI / NSColor / Android

    /// RGB 构造时已经限定为 0…255，逐通道保留原来的三位小数。
    private static let decimals = (0...255).map { String(format: "%.3f", Double($0) / 255) }

    /// `red: 0.447, green: 0.012, blue: 0.086`（原型 `f3(c.r)` 三通道带参数名）。
    private static func rgbArgs(_ color: RGB) -> String {
        "red: \(decimals[color.r]), green: \(decimals[color.g]), blue: \(decimals[color.b])"
    }

    /// `Color(red: 0.447, green: 0.012, blue: 0.086)`（show = copy，可直接编译）。
    static func swiftUIString(_ color: RGB) -> String {
        "Color(\(rgbArgs(color)))"
    }

    /// 显示：`srgbRed: 0.447, green: 0.012, blue: 0.086`（无前缀）。
    static func nsColorString(_ color: RGB) -> String {
        "srgbRed: \(decimals[color.r]), green: \(decimals[color.g]), blue: \(decimals[color.b])"
    }

    /// 复制：`NSColor(srgbRed: 0.447, green: 0.012, blue: 0.086, alpha: 1)`。
    static func nsColorFullString(_ color: RGB) -> String {
        "NSColor(srgbRed: \(decimals[color.r]), green: \(decimals[color.g]), blue: \(decimals[color.b]), alpha: 1)"
    }

    /// `0xFFRRGGBB`（show = copy）。
    static func androidString(_ color: RGB) -> String {
        "0xFF" + hexString(color).dropFirst()
    }

    // MARK: - OKLCH（v1.1 色值行；公式与精度照原型 oklchOf / formatValue）

    /// 数值栏显示与复制均为完整写法：`oklch(35.1% 0.139 21.9)`（原型 show == copy）。
    static func valueOKLCH(_ color: RGB) -> String {
        let value = oklch(color)
        return String(format: "oklch(%.1f%% %.3f %.1f)", value.l * 100, value.c, value.h)
    }

    /// sRGB → OKLCH（原型 oklchOf：线性化 → OKLab → 极坐标；C < 0.0001 时色相归 0）。
    static func oklch(_ color: RGB) -> (l: Double, c: Double, h: Double) {
        func lin(_ channel: Double) -> Double {
            let unit = channel / 255
            return unit <= 0.04045 ? unit / 12.92 : pow((unit + 0.055) / 1.055, 2.4)
        }
        let red = lin(Double(color.r))
        let green = lin(Double(color.g))
        let blue = lin(Double(color.b))
        let lStar = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let mStar = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let sStar = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        let lightness = 0.2104542553 * lStar + 0.793617785 * mStar - 0.0040720468 * sStar
        let opA = 1.9779984951 * lStar - 2.428592205 * mStar + 0.4505937099 * sStar
        let opB = 0.0259040371 * lStar + 0.7827717662 * mStar - 0.808675766 * sStar
        let chroma = (opA * opA + opB * opB).squareRoot()
        var hue = atan2(opB, opA) * 180 / .pi
        if hue < 0 { hue += 360 }
        if chroma < 0.0001 { hue = 0 }
        return (lightness, chroma, hue)
    }

    // MARK: - RGB <-> HSL

    static func hsl(_ color: RGB) -> HSL {
        let red = Double(color.r) / 255
        let green = Double(color.g) / 255
        let blue = Double(color.b) / 255
        let highest = max(red, green, blue)
        let lowest = min(red, green, blue)
        let lightness = (highest + lowest) / 2
        // 灰色没有色相也没有饱和度；白/黑同样饱和度为 0（此时 2-hi-lo 可能为 0，不能走除法）。
        guard highest != lowest else {
            return HSL(h: 0, s: 0, l: Int((lightness * 100).rounded()))
        }
        let delta = highest - lowest
        let saturation = lightness > 0.5
            ? delta / (2 - highest - lowest)
            : delta / (highest + lowest)
        let hue: Double
        switch highest {
        case red: hue = (green - blue) / delta + (green < blue ? 6 : 0)
        case green: hue = (blue - red) / delta + 2
        default: hue = (red - green) / delta + 4
        }
        return HSL(
            h: Int((hue / 6 * 360).rounded()) % 360,
            s: Int((saturation * 100).rounded()),
            l: Int((lightness * 100).rounded())
        )
    }

    static func rgb(_ color: HSL) -> RGB {
        let hueUnit = Double(color.h) / 360
        let sat = Double(color.s) / 100
        let light = Double(color.l) / 100
        guard sat > 0 else {
            let gray = Int((light * 255).rounded())
            return RGB(gray, gray, gray)
        }
        let qValue = light < 0.5 ? light * (1 + sat) : light + sat - light * sat
        let pValue = 2 * light - qValue
        func channel(_ position: Double) -> Int {
            var position = position
            if position < 0 { position += 1 }
            if position > 1 { position -= 1 }
            if position < 1.0 / 6 {
                return Int((pValue + (qValue - pValue) * 6 * position) * 255 + 0.5)
            }
            if position < 1.0 / 2 { return Int(qValue * 255 + 0.5) }
            if position < 2.0 / 3 {
                return Int((pValue + (qValue - pValue) * (2.0 / 3 - position) * 6) * 255 + 0.5)
            }
            return Int(pValue * 255 + 0.5)
        }
        return RGB(
            channel(hueUnit + 1.0 / 3),
            channel(hueUnit),
            channel(hueUnit - 1.0 / 3)
        )
    }
}
