import Foundation

/// 配色引擎（交接稿 `color-tool-v2-handoff/HANDOFF.md` §7–§8）：
/// 10 套通用预设、从当前取色衍生、阶梯与和谐、CSS / Markdown 导出。
/// 纯函数，无 UI 状态；所有色值与原型 `prototype-reference/app.canvas.tsx` 逐字对齐。
enum PaletteEngine {

    // MARK: - 枚举与元数据

    enum Source: String, CaseIterable, Identifiable {
        case preset, derive
        var id: String { rawValue }
    }

    enum Mode: String, CaseIterable, Identifiable {
        case light, dark
        var id: String { rawValue }
        var title: String { self == .light ? "明版" : "暗版" }
    }

    enum Perspective: String, CaseIterable, Identifiable {
        case roles, tints, harmony
        var id: String { rawValue }
    }

    /// 12 个角色键（原型 RoleKey）；网格行序见 `roleRows`。
    enum RoleKey: String, CaseIterable {
        case bg, surface, border, primary, secondary, accent
        case text, text2, onPrimary, success, warning, danger
    }

    struct RoleMeta {
        let key: RoleKey
        /// 色板格内短名（原型 ROLE_META.name）。
        let name: String
        /// 清单行全名（full）。
        let full: String
        /// CSS 变量名（css）。
        let css: String
        /// 用途说明（use）。
        let use: String
    }

    static let roleMeta: [RoleKey: RoleMeta] = {
        let items: [RoleMeta] = [
            RoleMeta(key: .bg, name: "背景", full: "主背景", css: "--color-bg", use: "页面最底层背景"),
            RoleMeta(key: .surface, name: "表面", full: "卡片表面", css: "--color-surface", use: "卡片、弹窗、输入框等承载内容的表面"),
            RoleMeta(key: .border, name: "边框", full: "边框 / 分割", css: "--color-border", use: "卡片描边、分割线、输入框边框"),
            RoleMeta(key: .primary, name: "主色", full: "主色", css: "--color-primary", use: "主按钮、选中态、关键链接"),
            RoleMeta(key: .secondary, name: "次按钮底色", full: "次要按钮底色（中性）", css: "--color-secondary", use: "次按钮底色、中性灰填充"),
            RoleMeta(key: .accent, name: "辅助色", full: "辅助色", css: "--color-accent", use: "标签、徽标、点缀（与品牌色形成对比的低饱和辅助色）"),
            RoleMeta(key: .text, name: "主文字", full: "主文字", css: "--color-text", use: "标题与正文"),
            RoleMeta(key: .text2, name: "次文字", full: "次文字", css: "--color-text-secondary", use: "说明、辅助信息、占位文字"),
            RoleMeta(key: .onPrimary, name: "按钮文字", full: "按钮文字", css: "--color-on-primary", use: "主色底上的文字与图标"),
            RoleMeta(key: .success, name: "成功", full: "成功", css: "--color-success", use: "成功状态、完成提示"),
            RoleMeta(key: .warning, name: "警告", full: "警告", css: "--color-warning", use: "需要注意的状态"),
            RoleMeta(key: .danger, name: "错误", full: "错误", css: "--color-danger", use: "错误、删除等危险操作")
        ]
        return Dictionary(uniqueKeysWithValues: items.map { ($0.key, $0) })
    }()

    /// 角色视角网格行序（原型 ROLE_ROWS）。
    static let roleRows: [[RoleKey]] = [
        [.bg, .surface, .border],
        [.primary, .secondary, .accent],
        [.text, .text2, .onPrimary],
        [.success, .warning, .danger]
    ]

    /// CSS 变量块内顺序（原型 CSS_ORDER）。
    static let cssOrder: [RoleKey] = [
        .bg, .surface, .border, .primary, .onPrimary, .secondary,
        .accent, .text, .text2, .success, .warning, .danger
    ]

    // MARK: - 一套配色（12 色）

    struct Scheme: Equatable {
        var bg: ColorFormat.RGB
        var surface: ColorFormat.RGB
        var border: ColorFormat.RGB
        var primary: ColorFormat.RGB
        var secondary: ColorFormat.RGB
        var accent: ColorFormat.RGB
        var text: ColorFormat.RGB
        var text2: ColorFormat.RGB
        var onPrimary: ColorFormat.RGB
        var success: ColorFormat.RGB
        var warning: ColorFormat.RGB
        var danger: ColorFormat.RGB

        subscript(key: RoleKey) -> ColorFormat.RGB {
            get {
                switch key {
                case .bg: bg
                case .surface: surface
                case .border: border
                case .primary: primary
                case .secondary: secondary
                case .accent: accent
                case .text: text
                case .text2: text2
                case .onPrimary: onPrimary
                case .success: success
                case .warning: warning
                case .danger: danger
                }
            }
            set {
                switch key {
                case .bg: bg = newValue
                case .surface: surface = newValue
                case .border: border = newValue
                case .primary: primary = newValue
                case .secondary: secondary = newValue
                case .accent: accent = newValue
                case .text: text = newValue
                case .text2: text2 = newValue
                case .onPrimary: onPrimary = newValue
                case .success: success = newValue
                case .warning: warning = newValue
                case .danger: danger = newValue
                }
            }
        }
    }

    // MARK: - 预设定义（原型 STYLES，PRESETS.md 第 3 节 · 中间版配色）

    /// 一套配色的 8 个逐套挑选色（语义 3 色全局固定，On Primary 由 Primary 推出）。
    struct Tone {
        let bg: String
        let surface: String
        let border: String
        let text: String
        let text2: String
        let secondary: String
        let primary: String
        let accent: String
    }

    struct Style: Identifiable {
        let id: String
        let name: String
        let light: Tone
        let dark: Tone

        static let all: [Style] = [
            Style(id: "minimal", name: "极简中性",
                  light: Tone(bg: "#F4F4F3", surface: "#FFFFFF", border: "#DADAD8",
                             text: "#1C1C1C", text2: "#666664", secondary: "#E9E9E7",
                             primary: "#1D1D1F", accent: "#4F7F7A"),
                  dark: Tone(bg: "#161616", surface: "#202020", border: "#383838",
                             text: "#F2F2F2", text2: "#A0A0A0", secondary: "#2A2A2A",
                             primary: "#F5F5F5", accent: "#7FB0A9")),
            Style(id: "saas", name: "科技 SaaS",
                  light: Tone(bg: "#E5EEFA", surface: "#FAFCFE", border: "#C3D3E8",
                             text: "#121826", text2: "#53607A", secondary: "#D8E3F2",
                             primary: "#2A62C4", accent: "#2D8580"),
                  dark: Tone(bg: "#0E1626", surface: "#162038", border: "#2B3850",
                             text: "#EAEFF8", text2: "#96A3BC", secondary: "#1F2940",
                             primary: "#749DE0", accent: "#5FAAA3")),
            Style(id: "warm", name: "暖色内容",
                  light: Tone(bg: "#F7EBD8", surface: "#FDFAF3", border: "#DACBB5",
                             text: "#231C14", text2: "#6E6254", secondary: "#EBDFCB",
                             primary: "#8F5B2E", accent: "#5F7F5B"),
                  dark: Tone(bg: "#21170C", surface: "#2D2216", border: "#463826",
                             text: "#F3EBDF", text2: "#B3A794", secondary: "#2F2821",
                             primary: "#D1996A", accent: "#97B190")),
            Style(id: "night", name: "暗夜深色",
                  light: Tone(bg: "#E3E4F6", surface: "#F5F6FC", border: "#C3C7E2",
                             text: "#13172A", text2: "#555B77", secondary: "#D6D9EE",
                             primary: "#404F86", accent: "#9C7B2E"),
                  dark: Tone(bg: "#090B1A", surface: "#131730", border: "#2F3450",
                             text: "#E8EAF3", text2: "#9AA0BC", secondary: "#1D2238",
                             primary: "#98A6D8", accent: "#D2B26A")),
            Style(id: "nature", name: "自然清新",
                  light: Tone(bg: "#E2EFDB", surface: "#F8FBF5", border: "#C2D6B8",
                             text: "#172019", text2: "#56655A", secondary: "#D8E6D0",
                             primary: "#2E6B58", accent: "#B0674A"),
                  dark: Tone(bg: "#0E1B12", surface: "#17251C", border: "#2D4033",
                             text: "#E9F0E8", text2: "#9BAA9D", secondary: "#212C23",
                             primary: "#7FB5A0", accent: "#CC8D6F"))
        ]

        static func == (lhs: Style, rhs: Style) -> Bool { lhs.id == rhs.id }
    }

    // MARK: - 基础换算（§7.1 / §7.2，与原型逐行对齐）

    /// 高精度 HSL：hue 度 [0,360)，sat / light 为 0…1 小数
    /// （原型 rgbToHsl 走 HSV 路径，保持全精度，不做整数取整）。
    struct HSLD {
        var hue: Double
        var sat: Double
        var light: Double
    }

    static func hslD(_ color: ColorFormat.RGB) -> HSLD {
        let hsv = ColorFormat.hsv(color)
        let lightness = hsv.val * (1 - hsv.sat / 2)
        let saturation = lightness == 0 || lightness == 1
            ? 0
            : (hsv.val - lightness) / min(lightness, 1 - lightness)
        return HSLD(hue: hsv.hue, sat: saturation, light: lightness)
    }

    /// HSL（0–100 封闭值域）→ RGB，算法即 §7.2 `hslHex`。
    static func hslHex(_ hue: Double, _ sat: Double, _ light: Double) -> ColorFormat.RGB {
        let saturation = min(max(sat, 0), 100) / 100
        let lightness = min(max(light, 0), 100) / 100
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        var huePos = hue.truncatingRemainder(dividingBy: 360)
        if huePos < 0 { huePos += 360 }
        huePos /= 60
        let mid = chroma * (1 - abs(huePos.truncatingRemainder(dividingBy: 2) - 1))
        let shift = lightness - chroma / 2
        var red = 0.0, green = 0.0, blue = 0.0
        if huePos < 1 { red = chroma; green = mid }
        else if huePos < 2 { red = mid; green = chroma }
        else if huePos < 3 { green = chroma; blue = mid }
        else if huePos < 4 { green = mid; blue = chroma }
        else if huePos < 5 { red = mid; blue = chroma }
        else { red = chroma; blue = mid }
        return ColorFormat.RGB(
            Int(((red + shift) * 255).rounded()),
            Int(((green + shift) * 255).rounded()),
            Int(((blue + shift) * 255).rounded())
        )
    }

    static func clamp(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        min(max(value, lower), upper)
    }

    /// 逐通道混合（原型 mixHex）：t = 0 取 a，t = 1 取 b。
    static func mix(_ a: ColorFormat.RGB, _ b: ColorFormat.RGB, _ t: Double) -> ColorFormat.RGB {
        func channel(_ x: Int, _ y: Int) -> Int {
            Int((Double(x) * (1 - t) + Double(y) * t).rounded())
        }
        return ColorFormat.RGB(channel(a.r, b.r), channel(a.g, b.g), channel(a.b, b.b))
    }

    // MARK: - 中性色与拼装（§7.3）

    private static let white = parse("#FFFFFF")
    private static let ink = parse("#111113")
    // 语义色（PRESETS.md 第 1 节 · 中间版）：明版深而不刺眼，暗版柔和不发光。
    private static let semanticLight: (ColorFormat.RGB, ColorFormat.RGB, ColorFormat.RGB) =
        (parse("#3B7A57"), parse("#8B6D2B"), parse("#A8433F"))
    private static let semanticDark: (ColorFormat.RGB, ColorFormat.RGB, ColorFormat.RGB) =
        (parse("#7DB28F"), parse("#C9A262"), parse("#D08A84"))

    private static func parse(_ hex: String) -> ColorFormat.RGB {
        ColorFormat.parseHex(hex) ?? ColorFormat.RGB(0, 0, 0)
    }

    /// 中性色 6 项（含同调次按钮底色 Secondary，PRESETS.md 第 6 节）。
    struct NeutralSet {
        var bg: ColorFormat.RGB
        var surface: ColorFormat.RGB
        var border: ColorFormat.RGB
        var text: ColorFormat.RGB
        var text2: ColorFormat.RGB
        var secondary: ColorFormat.RGB
    }

    /// On Primary：优先对白 / 对 #111113 对比更高者（§7.3）；
    /// 审计 06：两者都不足 AA 4.5:1 时扩大到纯黑 / 纯白取优（任意底色至少 4.58:1），
    /// 例如主色 #777777 白字仅 4.478 → 退纯黑 4.689。
    static func onPrimary(_ primary: ColorFormat.RGB) -> ColorFormat.RGB {
        let candidate = Contrast.ratio(primary, white) >= Contrast.ratio(primary, ink) ? white : ink
        if Contrast.ratio(primary, candidate) >= Contrast.normalAA { return candidate }
        return Contrast.ratio(primary, pureBlack) >= Contrast.ratio(primary, pureWhite)
            ? pureBlack : pureWhite
    }

    private static let pureBlack = ColorFormat.RGB(0, 0, 0)
    private static let pureWhite = ColorFormat.RGB(255, 255, 255)

    private static func assemble(
        _ neutral: NeutralSet,
        primary: ColorFormat.RGB, accent: ColorFormat.RGB,
        _ mode: Mode
    ) -> Scheme {
        let semantic = mode == .light ? semanticLight : semanticDark
        return Scheme(
            bg: neutral.bg, surface: neutral.surface, border: neutral.border,
            primary: primary, secondary: neutral.secondary, accent: accent,
            text: neutral.text, text2: neutral.text2, onPrimary: onPrimary(primary),
            success: semantic.0, warning: semantic.1, danger: semantic.2
        )
    }

    // MARK: - 三种来源（PRESETS.md 第 3、6、7 节）

    /// 通用产品配色：5 风格 × 明 / 暗，逐套固定 HEX（PRESETS.md 第 3 节）。
    static func presetScheme(_ style: Style, _ mode: Mode) -> Scheme {
        let tone = mode == .light ? style.light : style.dark
        let neutral = NeutralSet(
            bg: parse(tone.bg), surface: parse(tone.surface), border: parse(tone.border),
            text: parse(tone.text), text2: parse(tone.text2), secondary: parse(tone.secondary)
        )
        return assemble(neutral, primary: parse(tone.primary), accent: parse(tone.accent), mode)
    }

    /// 从当前取色衍生（PRESETS.md 第 6 节）：Primary = 基准原值；
    /// 中性色取锚点色相、饱和 clamp(S×0.3, 10, 24)（灰：220° / 6）；
    /// Accent 候选色相排除紫 / 红区、黄绿封顶，明度逐步调到对 Bg ≥ 3:1。
    static func deriveScheme(_ base: ColorFormat.RGB, _ mode: Mode) -> Scheme {
        let hsl = hslD(base)
        let satValue = hsl.sat * 100
        let grey = satValue < 8
        let neutralHue = grey ? 220 : hsl.hue
        let neutralSat = grey ? 6 : clamp(satValue * 0.3, 10, 24)

        let neutral = neutralTemplate(hue: neutralHue, sat: neutralSat, mode: mode)
        let accent = accentColor(
            hue: hsl.hue, satValue: satValue, grey: grey,
            bg: neutral.bg, mode: mode
        )
        return assemble(neutral, primary: base, accent: accent, mode)
    }

    /// 中性色 6 项模板（明 / 暗两套档位，§6）。
    static func neutralTemplate(hue: Double, sat: Double, mode: Mode) -> NeutralSet {
        switch mode {
        case .light:
            NeutralSet(
                bg: hslHex(hue, sat, 95),
                surface: hslHex(hue, sat * 0.5, 99),
                border: hslHex(hue, sat, 86),
                text: hslHex(hue, sat, 10),
                text2: hslHex(hue, sat * 0.6, 38),
                secondary: hslHex(hue, sat, 91)
            )
        case .dark:
            NeutralSet(
                bg: hslHex(hue, sat, 8),
                surface: hslHex(hue, sat, 12),
                border: hslHex(hue, sat, 22),
                text: hslHex(hue, sat * 0.5, 95),
                text2: hslHex(hue, sat * 0.6, 68),
                secondary: hslHex(hue, sat, 17)
            )
        }
    }

    /// Accent 色相：候选 h+150 / h+210 / h−30 / h+30，排除紫区 255–335°、红区 345–15°（§6）。
    static func accentColor(
        hue: Double, satValue: Double, grey: Bool,
        bg: ColorFormat.RGB, mode: Mode
    ) -> ColorFormat.RGB {
        var accentHue = 30.0
        var accentSat = 28.0
        if !grey {
            func excluded(_ x: Double) -> Bool {
                var y = x.truncatingRemainder(dividingBy: 360)
                if y < 0 { y += 360 }
                return (y >= 255 && y <= 335) || y >= 345 || y <= 15
            }
            let candidates = [hue + 150, hue + 210, hue - 30, hue + 30]
            accentHue = candidates.first { !excluded($0) } ?? hue + 150
            accentSat = clamp(satValue * 0.4, 26, 42)
            accentHue = accentHue.truncatingRemainder(dividingBy: 360)
            if accentHue < 0 { accentHue += 360 }
            // 黄绿区 50–110° 降到卡其，避免荧光感。
            if accentHue >= 50 && accentHue <= 110 { accentSat = min(accentSat, 30) }
        }

        var level = mode == .light ? 50.0 : 62.0
        // 方向按背景明暗（锚点可把背景改成任意亮度，不能只看 mode）。
        let darkBg = isDark(bg)
        while Contrast.ratio(hslHex(accentHue, accentSat, level), bg) < 3,
              darkBg ? level < 85 : level > 20 {
            level += darkBg ? 2 : -2
        }
        return hslHex(accentHue, accentSat, level)
    }

    /// 背景是否偏暗（锚点可能把背景改成任意亮度，方向必须按实际明暗判）。
    static func isDark(_ color: ColorFormat.RGB) -> Bool {
        Contrast.ratio(color, white) > Contrast.ratio(color, ink)
    }

    /// 阶梯视角 7 阶（§7.7）。
    static func tints(_ base: ColorFormat.RGB) -> [(label: String, color: ColorFormat.RGB)] {
        func mix(_ amount: Double, towardWhite: Bool) -> ColorFormat.RGB {
            func channel(_ value: Int) -> Int {
                let unit = Double(value)
                let next = towardWhite ? unit + (255 - unit) * amount : unit * (1 - amount)
                return Int(next.rounded())
            }
            return ColorFormat.RGB(channel(base.r), channel(base.g), channel(base.b))
        }
        return [
            ("向白 80%", mix(0.80, towardWhite: true)),
            ("向白 60%", mix(0.60, towardWhite: true)),
            ("向白 35%", mix(0.35, towardWhite: true)),
            ("基准", base),
            ("向黑 25%", mix(0.25, towardWhite: false)),
            ("向黑 45%", mix(0.45, towardWhite: false)),
            ("向黑 65%", mix(0.65, towardWhite: false))
        ]
    }

    /// 和谐分组（4 类色轮关系）：组名 + 该组合的色块（基准 + 偏移角）。
    struct HarmonyGroup {
        let title: String
        let items: [(label: String, color: ColorFormat.RGB)]
    }

    /// 和谐视角 4 类：近似色 / 互补色 / 分裂互补色 / 三色（偏移角沿用 §7.7 归一化，
    /// 新增三色 120° / 240°；每组重复基准色块以自洽表达「一色与…的组合」）。
    static func harmony(_ base: ColorFormat.RGB) -> [HarmonyGroup] {
        let hsl = hslD(base)
        let sat = min(hsl.sat * 100, 85)
        let light = clamp(hsl.light * 100, 35, 65)
        func at(_ delta: Double) -> ColorFormat.RGB { hslHex(hsl.hue + delta, sat, light) }
        return [
            HarmonyGroup(title: "近似色", items: [
                ("基准", base), ("-30°", at(-30)), ("+30°", at(30))
            ]),
            HarmonyGroup(title: "互补色", items: [
                ("基准", base), ("180°", at(180))
            ]),
            HarmonyGroup(title: "分裂互补色", items: [
                ("基准", base), ("150°", at(150)), ("210°", at(210))
            ]),
            HarmonyGroup(title: "三色", items: [
                ("基准", base), ("120°", at(120)), ("240°", at(240))
            ])
        ]
    }

    // MARK: - 警示角标（§5 ③）

    /// Primary 对 Bg < 3:1 时返回截断比值文案（如 `1.13:1`），否则 nil。
    static func primaryWarn(_ scheme: Scheme) -> String? {
        let result = Contrast.evaluate(fg: scheme.primary, bg: scheme.bg)
        return result.ratio < 3 ? Contrast.ratioText(result) : nil
    }

    // MARK: - 导出（§8）

    /// 来源名（§8.1 {来源名}）。
    static func sourceName(_ source: Source, style: Style, base: ColorFormat.RGB) -> String {
        switch source {
        case .preset: "\(style.name)（通用产品配色）"
        case .derive: "从当前取色衍生 · 基准 \(ColorFormat.hexString(base))"
        }
    }

    /// 复制 CSS 变量：明、暗两块，与当前显示的明 / 暗无关（§8.1）。
    static func cssVariables(sourceName: String, light: Scheme, dark: Scheme) -> String {
        func block(_ selector: String, _ scheme: Scheme) -> String {
            let lines = cssOrder.map { "  \(roleMeta[$0]!.css): \(ColorFormat.hexString(scheme[$0]));" }
            return "\(selector) {\n" + lines.joined(separator: "\n") + "\n}"
        }
        return "/* 配色参考 · \(sourceName) · 明 / 暗 */\n"
            + block(":root", light) + "\n\n"
            + block("[data-theme=\"dark\"]", dark) + "\n"
    }

}

/// 导出文本（§8.1/§8.2）：拆到扩展体，避开 `type_body_length`（枚举体已 350+）。
extension PaletteEngine {
    /// 复制角色清单：Markdown 表，当前显示的那一套（§8.2）。
    static func markdownList(
        source: Source, style: Style, base: ColorFormat.RGB,
        scheme: Scheme, mode: Mode
    ) -> String {
        let title = source == .preset ? style.name : "基准 \(ColorFormat.hexString(base))"
        let origin: String
        switch source {
        case .preset: origin = "通用产品配色 / \(style.name)"
        case .derive: origin = "从当前取色衍生（基准 \(ColorFormat.hexString(base))）"
        }
        let rows = roleRows.flatMap { $0 }.map { key in
            let meta = roleMeta[key]!
            return "| \(meta.full) | \(ColorFormat.hexString(scheme[key])) | \(meta.use) |"
        }
        return "## 配色参考 · \(title) · \(mode.title)\n\n"
            + "来源：\(origin)\n\n"
            + "| 角色 | 色值 | 用途 |\n| --- | --- | --- |\n"
            + rows.joined(separator: "\n") + "\n"
    }
}

// MARK: - 锚点衍生（真机新需求：取色填入任一角色）

extension PaletteEngine {
    /// 锚点衍生：`anchor` 角色 = 取色原值，其余角色围绕它重新衍生（"最优"可读配色）。
    /// 锚点为主色时即默认算法（与原 `deriveScheme(base, mode)` 一致）。
    static func deriveScheme(_ base: ColorFormat.RGB, _ mode: Mode, anchor: RoleKey) -> Scheme {
        guard anchor != .primary else { return deriveScheme(base, mode) }
        let hsl = hslD(base)
        let satValue = hsl.sat * 100
        let grey = satValue < 8
        let neutralHue = grey ? 220 : hsl.hue
        let neutralSat = grey ? 6 : clamp(satValue * 0.3, 10, 24)

        switch anchor {
        case .bg, .surface, .border, .secondary:
            // 背景 / 表面按锚点亮度选亮暗版式（不看请求的明 / 暗：浅色 bg 配暗字整套，深色配亮字）；
            // 边框 / 次按钮沿用当前明暗。
            let effective: Mode
            if anchor == .bg || anchor == .surface {
                effective = isDark(base) ? .dark : .light
            } else {
                effective = mode
            }
            var neutral = neutralTemplate(hue: neutralHue, sat: neutralSat, mode: effective)
            setNeutral(&neutral, anchor, base)
            // 审计 02：锚点把背景 / 表面改成任意亮度时，文字必须对实际 bg 达 4.5:1
            // （原逻辑在暗版浅底上仍选浅字 → 1.12:1）。
            (neutral.text, neutral.text2) = readableTexts(
                on: neutral.bg, text: neutral.text, text2: neutral.text2
            )
            return assemble(
                neutral,
                primary: brandColor(hue: hsl.hue, satValue: satValue, grey: grey,
                                    bg: neutral.bg, mode: effective),
                accent: accentColor(hue: hsl.hue, satValue: satValue, grey: grey,
                                    bg: neutral.bg, mode: effective),
                effective
            )
        case .text, .text2:
            // 文字锚点：按取色明度选亮 / 暗版式（亮色文字配暗底），保证文字对背景可读。
            let darkLayout = Contrast.ratio(base, white) < Contrast.ratio(base, ink)
            let effective = darkLayout ? Mode.dark : Mode.light
            var neutral = neutralTemplate(hue: neutralHue, sat: neutralSat, mode: effective)
            setNeutral(&neutral, anchor, base)
            return assemble(
                neutral,
                primary: brandColor(hue: hsl.hue, satValue: satValue, grey: grey,
                                    bg: neutral.bg, mode: effective),
                accent: accentColor(hue: hsl.hue, satValue: satValue, grey: grey,
                                    bg: neutral.bg, mode: effective),
                effective
            )
        case .accent:
            let neutral = neutralTemplate(hue: neutralHue, sat: neutralSat, mode: mode)
            // 辅助色占位 → 主色取互补色相，避免两者撞色。
            return assemble(
                neutral,
                primary: brandColor(hue: hsl.hue, satValue: satValue, grey: grey,
                                    bg: neutral.bg, mode: mode, hueOffset: 180),
                accent: base,
                mode
            )
        case .onPrimary:
            let neutral = neutralTemplate(hue: neutralHue, sat: neutralSat, mode: mode)
            let primary = primaryAgainst(
                base, hue: hsl.hue, satValue: satValue, grey: grey
            )
            var scheme = assemble(
                neutral,
                primary: primary,
                accent: accentColor(hue: hsl.hue, satValue: satValue, grey: grey,
                                    bg: neutral.bg, mode: mode),
                mode
            )
            scheme[.onPrimary] = base
            return scheme
        case .success, .warning, .danger:
            // 语义色独立于中性色：中性取灰，主色 / 辅助色沿取色色相，仅覆盖锚点。
            let neutral = neutralTemplate(hue: 220, sat: 6, mode: mode)
            var scheme = assemble(
                neutral,
                primary: brandColor(hue: hsl.hue, satValue: satValue, grey: grey,
                                    bg: neutral.bg, mode: mode),
                accent: accentColor(hue: hsl.hue, satValue: satValue, grey: grey,
                                    bg: neutral.bg, mode: mode),
                mode
            )
            scheme[anchor] = base
            return scheme
        case .primary:
            return deriveScheme(base, mode)
        }
    }

    /// 文字对背景可读性兜底：模板文字对 bg < 4.5 时退到纯黑 / 纯白（二者取对比高者，
    /// 任意底色下至少 4.58:1），次文字不足时从 bg 向主文字收紧到刚好 ≥ 4.5。
    static func readableTexts(
        on bg: ColorFormat.RGB, text: ColorFormat.RGB, text2: ColorFormat.RGB
    ) -> (ColorFormat.RGB, ColorFormat.RGB) {
        var main = text
        if Contrast.ratio(main, bg) < Contrast.normalAA {
            main = Contrast.ratio(pureBlack, bg) >= Contrast.ratio(pureWhite, bg)
                ? pureBlack : pureWhite
        }
        var secondary = text2
        if Contrast.ratio(secondary, bg) < Contrast.normalAA {
            var step = 0.1
            while step < 1, Contrast.ratio(mix(bg, main, step), bg) < Contrast.normalAA {
                step += 0.05
            }
            secondary = mix(bg, main, step)
        }
        return (main, secondary)
    }

    /// 自检比值：前景对一组底色的最小对比度（审计 03：卡片文字画在 surface 上，不能只查 bg）。
    static func minRatio(_ fg: ColorFormat.RGB, over bgs: [ColorFormat.RGB]) -> Double {
        bgs.map { Contrast.ratio(fg, $0) }.min() ?? 0
    }

    private static func setNeutral(_ neutral: inout NeutralSet, _ role: RoleKey, _ color: ColorFormat.RGB) {
        switch role {
        case .bg: neutral.bg = color
        case .surface: neutral.surface = color
        case .border: neutral.border = color
        case .secondary: neutral.secondary = color
        case .text: neutral.text = color
        case .text2: neutral.text2 = color
        default: break
        }
    }

    /// 品牌主色：取锚点色相 + 拉高饱和，明度保证对 Bg ≥ 3:1。
    static func brandColor(
        hue: Double, satValue: Double, grey: Bool,
        bg: ColorFormat.RGB, mode: Mode, hueOffset: Double = 0
    ) -> ColorFormat.RGB {
        var shifted = (hue + hueOffset).truncatingRemainder(dividingBy: 360)
        if shifted < 0 { shifted += 360 }
        let sat = grey ? 12 : clamp(satValue, 45, 72)
        let darkBg = isDark(bg)
        var level = darkBg ? 62.0 : 42.0
        while Contrast.ratio(hslHex(shifted, sat, level), bg) < 3,
              darkBg ? level < 88 : level > 15 {
            level += darkBg ? 2 : -2
        }
        return hslHex(shifted, sat, level)
    }

    /// onPrimary 锚点：主色取与「按钮文字」对比 ≥ 4.5 的同色相深 / 浅色。
    /// 审计 06：搜索范围放宽到 0…100；仍不达标（按钮文字本身落在中灰带）时退纯黑 / 纯白取优，
    /// 保证锚点文字（用户色）保留的同时按钮文字对主色 ≥ 4.5。
    private static func primaryAgainst(
        _ text: ColorFormat.RGB, hue: Double, satValue: Double, grey: Bool
    ) -> ColorFormat.RGB {
        let sat = grey ? 12 : clamp(satValue, 45, 72)
        let textIsLight = Contrast.ratio(text, white) < Contrast.ratio(text, ink)
        var level = textIsLight ? 30.0 : 85.0
        while Contrast.ratio(hslHex(hue, sat, level), text) < Contrast.normalAA,
              textIsLight ? level > 0 : level < 100 {
            level += textIsLight ? -2 : 2
        }
        let candidate = hslHex(hue, sat, level)
        if Contrast.ratio(candidate, text) >= Contrast.normalAA { return candidate }
        return Contrast.ratio(text, pureBlack) >= Contrast.ratio(text, pureWhite)
            ? pureBlack : pureWhite
    }
}
