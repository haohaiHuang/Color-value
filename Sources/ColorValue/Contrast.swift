import Foundation

/// WCAG 2.1 对比度计算与判定。
///
/// 阈值来自 WCAG 2.1 §1.4.3（正常字号）与 §1.4.6（大字号）：
/// 大字号指 ≥18pt 常规或 ≥14pt 粗体，本模块只按阈值判定，不判断实际字号。
enum Contrast {
    static let graphics: Double = 3.0
    static let normalAA: Double = 4.5
    static let normalAAA: Double = 7.0
    static let largeAA: Double = 3.0
    static let largeAAA: Double = 4.5

    struct Result: Equatable {
        /// 向下截断两位小数的比值，如 `4.98`（交接稿 §5.5）。
        let ratio: Double
        let normalAA: Bool
        let normalAAA: Bool
        let largeAA: Bool
        let largeAAA: Bool
    }

    // 8 位 sRGB 只有 256 个输入。保留原公式和运算顺序，避免每次判级调用六次 pow。
    private static let linear = (0...255).map { value in
        let unit = Double(value) / 255
        return unit <= 0.03928 ? unit / 12.92 : pow((unit + 0.055) / 1.055, 2.4)
    }

    static func relativeLuminance(_ color: ColorFormat.RGB) -> Double {
        0.2126 * linear[color.r] + 0.7152 * linear[color.g] + 0.0722 * linear[color.b]
    }

    /// 对比度比值，范围 1...21，与前后顺序无关。
    static func ratio(_ first: ColorFormat.RGB, _ second: ColorFormat.RGB) -> Double {
        let lumFirst = relativeLuminance(first)
        let lumSecond = relativeLuminance(second)
        let lighter = max(lumFirst, lumSecond)
        let darker = min(lumFirst, lumSecond)
        return (lighter + 0.05) / (darker + 0.05)
    }

    static func evaluate(fg: ColorFormat.RGB, bg: ColorFormat.RGB) -> Result {
        let value = ratio(fg, bg)
        return Result(
            ratio: (value * 100).rounded(.down) / 100,
            normalAA: value >= normalAA,
            normalAAA: value >= normalAAA,
            largeAA: value >= largeAA,
            largeAAA: value >= largeAAA
        )
    }

    /// 显示用比值：向下截断两位小数，整数不带小数（如 `21:1`、`4.98:1`）。
    static func ratioText(_ result: Result) -> String {
        if result.ratio == result.ratio.rounded(.down) {
            return String(format: "%.0f:1", result.ratio)
        }
        return String(format: "%.2f:1", result.ratio)
    }

    /// 四档评价文案；「※ 」前缀由界面添加。
    static func verdictText(_ result: Result) -> String {
        if result.normalAAA {
            return "WCAG 评价：达到 AAA 级（≥ 7:1），正文与小字均清晰易读"
        }
        if result.normalAA {
            return "WCAG 评价：通过 AA 级（≥ 4.5:1），未达 AAA，建议加深对比"
        }
        if result.largeAA {
            return "WCAG 评价：未达 AA 级（< 4.5:1），仅大字尚可，建议加深对比"
        }
        return "WCAG 评价：未通过（< 3:1），对比不足，请调整配色"
    }
}
