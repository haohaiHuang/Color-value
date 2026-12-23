import Testing
@testable import ColorValue

/// 仅使用 c225e8b 与修复版共有的入口，便于在两个源码快照上回放。
@Suite("历史回归 · 复制与配色")
struct HistoricalRegressionTests {
    private typealias RGB = ColorFormat.RGB

    @Test("task-36 每个通道的 256 个值均复制为带参数名的三位小数", arguments: ["swiftui", "nscolor"])
    func nativeColorLiterals(format: String) throws {
        // 用整数求最近的千分位，独立于产品的浮点格式化。
        func decimal(_ value: Int) -> String {
            let n = (value * 1000 + 127) / 255
            return "\(n / 1000)." + String("00\(n % 1000)".suffix(3))
        }
        for v in 0...255 {
            let c = RGB(v, 255 - v, (v + 73) % 256)
            let channels = "\(decimal(c.r)), green: \(decimal(c.g)), blue: \(decimal(c.b))"
            let expected = format == "swiftui"
                ? "Color(red: \(channels))"
                : "NSColor(srgbRed: \(channels), alpha: 1)"
            try #require(ColorFormat.copyString(format, c) == expected)
        }
    }

    // 灰阶与彩色都要覆盖，另保留穷举找到的旧版最差值和修复后最贴近 AA 的底色。
    private var samples: [RGB] {
        [RGB(0x17, 0x8C, 0x33), RGB(0x7C, 0x72, 0x90)] +
            (0...255).flatMap { v in [RGB(v, v, v), RGB(255 - v, v, (v * 73) % 256)] }
    }

    @Test("task-38 明暗两版保留指定背景，主次文字均对实际背景达到 AA")
    func anchoredBackground() throws {
        for color in samples {
            for mode in [PaletteEngine.Mode.light, .dark] {
                let scheme = PaletteEngine.deriveScheme(color, mode, anchor: .bg)
                try #require(scheme.bg == color)
                for text in [scheme.text, scheme.text2] {
                    try #require(Contrast.ratio(text, color) >= 4.5, "\(mode) / \(color) / \(text)")
                }
            }
        }
    }

    @Test("task-48 自动按钮文字在 AA 边界仍满足未舍入的 4.5")
    func automaticButtonText() throws {
        for color in samples {
            let text = PaletteEngine.onPrimary(color)
            try #require(Contrast.ratio(text, color) >= 4.5, "\(color) / \(text)")
        }
    }

    @Test("task-48 固定按钮文字时原色不变，反推的按钮底色达到 AA")
    func anchoredButtonText() throws {
        for color in samples {
            for mode in [PaletteEngine.Mode.light, .dark] {
                let scheme = PaletteEngine.deriveScheme(color, mode, anchor: .onPrimary)
                try #require(scheme.onPrimary == color)
                try #require(Contrast.ratio(color, scheme.primary) >= 4.5, "\(mode) / \(color)")
            }
        }
    }
}
