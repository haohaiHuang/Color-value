import Testing
@testable import ColorValue

/// 配色引擎验收：PRESETS.md（中间版配色）第 3、4、6、7 节验算表与 §8 导出格式逐项对照。
@Suite("配色引擎")
struct PaletteEngineTests {
    private typealias Engine = PaletteEngine
    private typealias Scheme = PaletteEngine.Scheme

    /// 可读性自检三值（PRESETS.md 第 7 节）：主文字/背景、次文字/背景、按钮文字/主色，向下截断两位。
    private typealias Checks = (text: Double, text2: Double, onPrimary: Double)

    private func style(_ id: String) -> PaletteEngine.Style {
        PaletteEngine.Style.all.first { $0.id == id }!
    }

    private func hex(_ text: String) -> ColorFormat.RGB {
        ColorFormat.parseHex(text)!
    }

    /// 12 角色逐项比对（期望表按 RoleKey 原始值给 hex）。
    private func expectScheme(
        _ got: Scheme, _ expected: [String: String],
        _ label: String, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        for (key, want) in expected {
            let role = PaletteEngine.RoleKey(rawValue: key)!
            #expect(
                ColorFormat.hexString(got[role]) == want,
                "\(label) · \(key) 应为 \(want)，实得 \(ColorFormat.hexString(got[role]))",
                sourceLocation: sourceLocation
            )
        }
    }

    private func checks(_ scheme: Scheme) -> Checks {
        (
            text: Contrast.evaluate(fg: scheme.text, bg: scheme.bg).ratio,
            text2: Contrast.evaluate(fg: scheme.text2, bg: scheme.bg).ratio,
            onPrimary: Contrast.evaluate(fg: scheme.onPrimary, bg: scheme.primary).ratio
        )
    }

    // MARK: - PRESETS.md 第 3 节 十套预设

    private static let presetTable: [(id: String, mode: PaletteEngine.Mode, colors: [String: String])] = [
        ("minimal", .light, [
            "bg": "#F4F4F3", "surface": "#FFFFFF", "border": "#DADAD8",
            "primary": "#1D1D1F", "secondary": "#E9E9E7", "accent": "#4F7F7A",
            "text": "#1C1C1C", "text2": "#666664", "onPrimary": "#FFFFFF",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("minimal", .dark, [
            "bg": "#161616", "surface": "#202020", "border": "#383838",
            "primary": "#F5F5F5", "secondary": "#2A2A2A", "accent": "#7FB0A9",
            "text": "#F2F2F2", "text2": "#A0A0A0", "onPrimary": "#111113",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ]),
        ("saas", .light, [
            "bg": "#E5EEFA", "surface": "#FAFCFE", "border": "#C3D3E8",
            "primary": "#2A62C4", "secondary": "#D8E3F2", "accent": "#2D8580",
            "text": "#121826", "text2": "#53607A", "onPrimary": "#FFFFFF",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("saas", .dark, [
            "bg": "#0E1626", "surface": "#162038", "border": "#2B3850",
            "primary": "#749DE0", "secondary": "#1F2940", "accent": "#5FAAA3",
            "text": "#EAEFF8", "text2": "#96A3BC", "onPrimary": "#111113",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ]),
        ("warm", .light, [
            "bg": "#F7EBD8", "surface": "#FDFAF3", "border": "#DACBB5",
            "primary": "#8F5B2E", "secondary": "#EBDFCB", "accent": "#5F7F5B",
            "text": "#231C14", "text2": "#6E6254", "onPrimary": "#FFFFFF",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("warm", .dark, [
            "bg": "#21170C", "surface": "#2D2216", "border": "#463826",
            "primary": "#D1996A", "secondary": "#2F2821", "accent": "#97B190",
            "text": "#F3EBDF", "text2": "#B3A794", "onPrimary": "#111113",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ]),
        ("night", .light, [
            "bg": "#E3E4F6", "surface": "#F5F6FC", "border": "#C3C7E2",
            "primary": "#404F86", "secondary": "#D6D9EE", "accent": "#9C7B2E",
            "text": "#13172A", "text2": "#555B77", "onPrimary": "#FFFFFF",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("night", .dark, [
            "bg": "#090B1A", "surface": "#131730", "border": "#2F3450",
            "primary": "#98A6D8", "secondary": "#1D2238", "accent": "#D2B26A",
            "text": "#E8EAF3", "text2": "#9AA0BC", "onPrimary": "#111113",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ]),
        ("nature", .light, [
            "bg": "#E2EFDB", "surface": "#F8FBF5", "border": "#C2D6B8",
            "primary": "#2E6B58", "secondary": "#D8E6D0", "accent": "#B0674A",
            "text": "#172019", "text2": "#56655A", "onPrimary": "#FFFFFF",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("nature", .dark, [
            "bg": "#0E1B12", "surface": "#17251C", "border": "#2D4033",
            "primary": "#7FB5A0", "secondary": "#212C23", "accent": "#CC8D6F",
            "text": "#E9F0E8", "text2": "#9BAA9D", "onPrimary": "#111113",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ])
    ]

    @Test("10 套预设 12 色与 PRESETS.md 第 3 节总表逐项一致")
    func presetSchemes() {
        for row in Self.presetTable {
            let scheme = Engine.presetScheme(style(row.id), row.mode)
            expectScheme(scheme, row.colors, "\(row.id)-\(row.mode.rawValue)")
        }
    }

    @Test("PRESETS.md 第 9 节验收线：主文字 ≥ 7、次文字 ≥ 4.5、按钮文字 ≥ 4.5、Accent ≥ 3、无 ⚠ 角标")
    func presetFloors() {
        for row in Self.presetTable {
            let scheme = Engine.presetScheme(style(row.id), row.mode)
            let value = checks(scheme)
            let label = "\(row.id)-\(row.mode.rawValue)"
            #expect(value.text >= 7, "\(label) 主文字 \(value.text)")
            #expect(value.text2 >= 4.5, "\(label) 次文字 \(value.text2)")
            #expect(value.onPrimary >= 4.5, "\(label) 按钮文字 \(value.onPrimary)")
            let accent = Contrast.evaluate(fg: scheme.accent, bg: scheme.bg).ratio
            #expect(accent >= 3, "\(label) Accent \(accent)")
            #expect(Engine.primaryWarn(scheme) == nil, "\(label) 不应有角标")
        }
    }

    // MARK: - PRESETS.md 第 7 节 衍生 #0A84FF

    @Test("衍生 #0A84FF 明 / 暗与 PRESETS.md 7.1 表一致，自检 15.73 / 5.65 / 5.17 与 16.50 / 8.11 / 5.17")
    func deriveBase0A84FF() {
        let base = hex("#0A84FF")
        let light = Engine.deriveScheme(base, .light)
        expectScheme(light, [
            "bg": "#EFF2F5", "surface": "#FCFCFD", "border": "#D3DBE4",
            "primary": "#0A84FF", "onPrimary": "#111113",
            "secondary": "#E3E8EE", "accent": "#8B8B4B",
            "text": "#131920", "text2": "#53616F",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ], "derive-0A84FF-light")
        let lightChecks = checks(light)
        #expect(lightChecks.text == 15.73)
        #expect(lightChecks.text2 == 5.65)
        #expect(lightChecks.onPrimary == 5.17)
        #expect(Contrast.evaluate(fg: light.accent, bg: light.bg).ratio == 3.17)

        let dark = Engine.deriveScheme(base, .dark)
        expectScheme(dark, [
            "bg": "#101419", "surface": "#171F26", "border": "#2B3846",
            "primary": "#0A84FF", "onPrimary": "#111113",
            "secondary": "#212B36", "accent": "#BBBB81",
            "text": "#F1F2F4", "text2": "#A2ADB9",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ], "derive-0A84FF-dark")
        let darkChecks = checks(dark)
        #expect(darkChecks.text == 16.50)
        #expect(darkChecks.text2 == 8.11)
        #expect(darkChecks.onPrimary == 5.17)
        #expect(Contrast.evaluate(fg: dark.accent, bg: dark.bg).ratio == 9.27)
    }

    // MARK: - §7.7 阶梯与和谐

    @Test("阶梯默认 #0A84FF 七阶与 §5 实测一致")
    func tintsDefault() {
        let got = Engine.tints(hex("#0A84FF")).map { ColorFormat.hexString($0.color) }
        #expect(got == ["#CEE6FF", "#9DCEFF", "#60AFFF", "#0A84FF", "#0863BF", "#06498C", "#042E59"])
    }

    @Test("和谐 4 类分组：近似 / 互补 / 分裂互补 / 三色（偏移角与 §7.7 一致 + 三色 120/240）")
    func harmonyDefault() {
        let groups = Engine.harmony(hex("#0A84FF"))
        #expect(groups.map { $0.title } == ["近似色", "互补色", "分裂互补色", "三色"])
        #expect(groups.map { $0.items.count } == [3, 2, 3, 3])
        #expect(groups.map { $0.items.map { $0.label } } == [
            ["基准", "-30°", "+30°"],
            ["基准", "180°"],
            ["基准", "150°", "210°"],
            ["基准", "120°", "240°"]
        ])
        #expect(groups.map { $0.items.map { ColorFormat.hexString($0.color) } } == [
            ["#0A84FF", "#1CECED", "#1D1CED"],
            ["#0A84FF", "#ED851C"],
            ["#0A84FF", "#ED1D1C", "#ECED1C"],
            ["#0A84FF", "#ED1C84", "#84ED1C"]
        ])
    }

    // MARK: - PRESETS.md 第 7 节 边界色

    private static let boundaryTable: [(base: String, mode: PaletteEngine.Mode, colors: [String: String])] = [
        ("#000000", .light, [
            "bg": "#F1F2F3", "surface": "#FCFCFD", "border": "#D9DBDD",
            "primary": "#000000", "secondary": "#E7E8E9", "accent": "#A3805C",
            "text": "#18191B", "text2": "#5D6064", "onPrimary": "#FFFFFF",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("#000000", .dark, [
            "bg": "#131416", "surface": "#1D1E20", "border": "#35373B",
            "primary": "#000000", "secondary": "#292A2E", "accent": "#B99E83",
            "text": "#F2F2F3", "text2": "#AAACB0", "onPrimary": "#FFFFFF",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ]),
        ("#FFFFFF", .light, [
            "bg": "#F1F2F3", "surface": "#FCFCFD", "border": "#D9DBDD",
            "primary": "#FFFFFF", "secondary": "#E7E8E9", "accent": "#A3805C",
            "text": "#18191B", "text2": "#5D6064", "onPrimary": "#111113",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("#FFFFFF", .dark, [
            "bg": "#131416", "surface": "#1D1E20", "border": "#35373B",
            "primary": "#FFFFFF", "secondary": "#292A2E", "accent": "#B99E83",
            "text": "#F2F2F3", "text2": "#AAACB0", "onPrimary": "#111113",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ]),
        ("#808080", .light, [
            "bg": "#F1F2F3", "surface": "#FCFCFD", "border": "#D9DBDD",
            "primary": "#808080", "secondary": "#E7E8E9", "accent": "#A3805C",
            "text": "#18191B", "text2": "#5D6064", "onPrimary": "#111113",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("#808080", .dark, [
            "bg": "#131416", "surface": "#1D1E20", "border": "#35373B",
            "primary": "#808080", "secondary": "#292A2E", "accent": "#B99E83",
            "text": "#F2F2F3", "text2": "#AAACB0", "onPrimary": "#111113",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ]),
        ("#FFD60A", .light, [
            "bg": "#F5F4EF", "surface": "#FDFDFC", "border": "#E4E1D3",
            "primary": "#FFD60A", "secondary": "#EEECE3", "accent": "#4D91B3",
            "text": "#201E13", "text2": "#6F6A53", "onPrimary": "#111113",
            "success": "#3B7A57", "warning": "#8B6D2B", "danger": "#A8433F"
        ]),
        ("#FFD60A", .dark, [
            "bg": "#191810", "surface": "#262317", "border": "#46412B",
            "primary": "#FFD60A", "secondary": "#363221", "accent": "#77ABC5",
            "text": "#F4F3F1", "text2": "#B9B5A2", "onPrimary": "#111113",
            "success": "#7DB28F", "warning": "#C9A262", "danger": "#D08A84"
        ])
    ]

    /// PRESETS.md 7.2 ⚠ 角标列：仅列出有角标的组合，缺席即为无角标。
    private static let boundaryWarn: [String: String] = [
        "#000000-dark": "1.13:1",
        "#FFFFFF-light": "1.12:1",
        "#FFD60A-light": "1.28:1"
    ]

    /// PRESETS.md 7.2 自检列：主文字/背景 · 次文字/背景 · 按钮文字/主色。
    private static let boundaryChecks: [String: Checks] = [
        "#000000-light": (text: 15.69, text2: 5.63, onPrimary: 21),
        "#000000-dark": (text: 16.47, text2: 8.10, onPrimary: 21),
        "#FFFFFF-light": (text: 15.69, text2: 5.63, onPrimary: 18.86),
        "#FFFFFF-dark": (text: 16.47, text2: 8.10, onPrimary: 18.86),
        "#808080-light": (text: 15.69, text2: 5.63, onPrimary: 4.77),
        "#808080-dark": (text: 16.47, text2: 8.10, onPrimary: 4.77),
        "#FFD60A-light": (text: 15.17, text2: 4.93, onPrimary: 13.35),
        "#FFD60A-dark": (text: 16.05, text2: 8.64, onPrimary: 13.35)
    ]

    @Test("四种边界色明暗两版与 PRESETS.md 7.2 表一致；⚠ 仅在 Primary 对 Bg < 3:1 时出现")
    func boundaryColors() {
        for row in Self.boundaryTable {
            let label = "\(row.base)-\(row.mode.rawValue)"
            let scheme = Engine.deriveScheme(hex(row.base), row.mode)
            expectScheme(scheme, row.colors, label)
            #expect(Engine.primaryWarn(scheme) == Self.boundaryWarn[label], "\(label) 角标")

            let got = checks(scheme)
            let want = Self.boundaryChecks[label]!
            #expect(got.text == want.text, "\(label) 自检1 \(got.text)")
            #expect(got.text2 == want.text2, "\(label) 自检2 \(got.text2)")
            #expect(got.onPrimary == want.onPrimary, "\(label) 自检3 \(got.onPrimary)")
        }
    }

    // MARK: - §8 导出

    @Test("复制 CSS 变量：衍生 #0A84FF 输出与 §8.1 实测逐字一致")
    func cssExport() {
        let base = hex("#0A84FF")
        let got = Engine.cssVariables(
            sourceName: Engine.sourceName(.derive, style: style("minimal"), base: base),
            light: Engine.deriveScheme(base, .light),
            dark: Engine.deriveScheme(base, .dark)
        )
        let want = """
        /* 配色参考 · 从当前取色衍生 · 基准 #0A84FF · 明 / 暗 */
        :root {
          --color-bg: #EFF2F5;
          --color-surface: #FCFCFD;
          --color-border: #D3DBE4;
          --color-primary: #0A84FF;
          --color-on-primary: #111113;
          --color-secondary: #E3E8EE;
          --color-accent: #8B8B4B;
          --color-text: #131920;
          --color-text-secondary: #53616F;
          --color-success: #3B7A57;
          --color-warning: #8B6D2B;
          --color-danger: #A8433F;
        }

        [data-theme="dark"] {
          --color-bg: #101419;
          --color-surface: #171F26;
          --color-border: #2B3846;
          --color-primary: #0A84FF;
          --color-on-primary: #111113;
          --color-secondary: #212B36;
          --color-accent: #BBBB81;
          --color-text: #F1F2F4;
          --color-text-secondary: #A2ADB9;
          --color-success: #7DB28F;
          --color-warning: #C9A262;
          --color-danger: #D08A84;
        }

        """
        #expect(got == want)
    }

    @Test("复制角色清单：表头、12 行顺序与 §8.2 一致（角色名按真机调试要求改全中文）")
    func markdownExport() {
        let base = hex("#0A84FF")
        let got = Engine.markdownList(
            source: .derive, style: style("minimal"), base: base,
            scheme: Engine.deriveScheme(base, .light), mode: .light
        )
        let head = "## 配色参考 · 基准 #0A84FF · 明版\n\n来源：从当前取色衍生（基准 #0A84FF）\n\n"
        #expect(got.hasPrefix(head + "| 角色 | 色值 | 用途 |\n| --- | --- | --- |\n"))
        let lines = got.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(lines.count == 19) // 标题 + 空行 + 来源 + 空行 + 表头 + 分隔 + 12 行 + 末尾空
        #expect(lines[6] == "| 主背景 | #EFF2F5 | 页面最底层背景 |")
        #expect(lines[17] == "| 错误 | #A8433F | 错误、删除等危险操作 |")
        #expect(got.hasSuffix("\n"))
    }

    @Test("通用预设的来源名与清单标题按 §8 拼装")
    func presetExportNames() {
        let name = Engine.sourceName(.preset, style: style("saas"), base: hex("#000000"))
        #expect(name == "科技 SaaS（通用产品配色）")
        let got = Engine.markdownList(
            source: .preset, style: style("saas"), base: hex("#000000"),
            scheme: Engine.presetScheme(style("saas"), .dark), mode: .dark
        )
        #expect(got.hasPrefix("## 配色参考 · 科技 SaaS · 暗版\n\n来源：通用产品配色 / 科技 SaaS\n"))
    }

    @Test("锚点衍生：取色填入任一角色，其余围绕锚点重算且可读性成立")
    func anchoredDerive() {
        let base = hex("#720316")
        for anchor in Engine.RoleKey.allCases {
            for mode in [PaletteEngine.Mode.light, .dark] {
                let scheme = Engine.deriveScheme(base, mode, anchor: anchor)
                #expect(
                    ColorFormat.hexString(scheme[anchor]) == "#720316",
                    "\(anchor) / \(mode) 应等于取色"
                )
                if anchor == .primary {
                    #expect(scheme == Engine.deriveScheme(base, mode), "主色锚点应与默认算法一致")
                }
                if ![.bg, .surface, .text, .text2].contains(anchor) {
                    #expect(
                        Contrast.ratio(scheme.text, scheme.bg) >= 4.5,
                        "\(anchor) / \(mode) 文字对背景应 ≥ 4.5"
                    )
                }
                if anchor != .onPrimary {
                    #expect(
                        Contrast.ratio(scheme.onPrimary, scheme.primary) >= 4.5,
                        "\(anchor) / \(mode) 按钮文字对主色应 ≥ 4.5"
                    )
                }
            }
        }
    }

    @Test("审计 02/03：浅底锚点文字对实际背景 ≥ 4.5，自检取 bg 与 surface 的较差值")
    func auditReadability() {
        for base in ["#FFFFFF", "#000000", "#777777", "#FF0000", "#720316"].map(hex) {
            for mode in [PaletteEngine.Mode.light, .dark] {
                let scheme = Engine.deriveScheme(base, mode, anchor: .bg)
                #expect(ColorFormat.hexString(scheme.bg) == ColorFormat.hexString(base))
                let main = Contrast.ratio(scheme.text, scheme.bg)
                let secondary = Contrast.ratio(scheme.text2, scheme.bg)
                let label = "\(ColorFormat.hexString(base)) / \(mode)：主 \(main) 次 \(secondary)"
                #expect(main >= 4.5, "\(label) 主文字应 ≥ 4.5")
                #expect(secondary >= 4.5, "\(label) 次文字应 ≥ 4.5")
            }
        }
        // 审计 03 反例：预设暗版把「表面」覆盖成白色，主背景仍是深色 ——
        // 卡片上的文字实际约 1.12:1，自检须按 bg / surface 较差值暴露。
        var overridden = Engine.presetScheme(style("minimal"), .dark)
        overridden[.surface] = hex("#FFFFFF")
        let cardWorst = Engine.minRatio(overridden.text, over: [overridden.bg, overridden.surface])
        #expect(cardWorst < 1.5, "表面白卡上的主文字应被识别为不达标，实得 \(cardWorst)")
        // 正常派生：两种底色都达标
        let derived = Engine.deriveScheme(hex("#720316"), .light)
        #expect(Engine.minRatio(derived.text, over: [derived.bg, derived.surface]) >= 4.5)
    }

    @Test("审计 06：按钮文字二选一不足 4.5 时扩大候选（纯黑/白），判定用未舍入比值")
    func onPrimaryAA() {
        // #777777：白 4.478 / 近黑 4.212 均不足 → 纯黑 4.689
        let grey = hex("#777777")
        let chosen = Engine.onPrimary(grey)
        #expect(ColorFormat.hexString(chosen) == "#000000")
        #expect(Contrast.ratio(chosen, grey) >= Contrast.normalAA)
        // 灰阶扫描：任意主色选出的按钮文字都 ≥ 4.5
        for v in stride(from: 0, through: 255, by: 15) {
            let primary = ColorFormat.RGB(v, v, v)
            #expect(Contrast.ratio(Engine.onPrimary(primary), primary) >= Contrast.normalAA)
        }
        // 未舍入比值判定：白对 #777777 实为 4.478，显示截断 4.47，不得判 AA 通过
        let result = Contrast.evaluate(fg: hex("#FFFFFF"), bg: grey)
        #expect(result.ratio == 4.47)
        #expect(!result.normalAA)
        // 按钮文字锚点：中灰文字 + 任意色相，主色仍保证 ≥ 4.5
        for mode in [PaletteEngine.Mode.light, .dark] {
            let scheme = Engine.deriveScheme(grey, mode, anchor: .onPrimary)
            #expect(ColorFormat.hexString(scheme.onPrimary) == "#777777")
            #expect(Contrast.ratio(scheme.onPrimary, scheme.primary) >= Contrast.normalAA)
        }
    }

    @Test("审计 T1：锚点衍生 12 角色 × 明暗矩阵（多底色）锚点保留 + 可读性")
    func anchoredDeriveMatrix() {
        for base in ["#720316", "#FFFFFF", "#000000", "#777777", "#FF0000"].map(hex) {
            for mode in [PaletteEngine.Mode.light, .dark] {
                for anchor in Engine.RoleKey.allCases {
                    let scheme = Engine.deriveScheme(base, mode, anchor: anchor)
                    let baseHex = ColorFormat.hexString(base)
                    let label = "\(baseHex) \(mode) \(anchor)"
                    #expect(ColorFormat.hexString(scheme[anchor]) == baseHex, "\(label) 锚点应保留")
                    #expect(
                        Contrast.ratio(scheme.onPrimary, scheme.primary) >= Contrast.normalAA,
                        "\(label) 按钮文字对主色应 ≥ 4.5"
                    )
                    if anchor != .text && anchor != .text2 {
                        #expect(
                            Contrast.ratio(scheme.text, scheme.bg) >= Contrast.normalAA,
                            "\(label) 主文字对背景应 ≥ 4.5"
                        )
                        #expect(
                            Contrast.ratio(scheme.text2, scheme.bg) >= Contrast.normalAA,
                            "\(label) 次文字对背景应 ≥ 4.5"
                        )
                    }
                }
            }
        }
    }
}
