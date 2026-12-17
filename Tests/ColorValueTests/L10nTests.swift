import Testing
@testable import ColorValue

/// 界面语言（task-23）：tr / 角色名 / 主菜单翻译的查表与回退行为，
/// 以及「导出不随语言变」的守护（HANDOFF §8 硬要求）。
/// `@MainActor`：与 L10n.lang「仅主线程读写」的约束对齐；
/// 单用例串行，避免用例间并发互踩全局语言态。
@MainActor
@Suite("界面语言")
struct L10nTests {
    @Test("中文态原样返回；英文态查表、未知键回退；菜单标题归一后按语言输出")
    func languageBasics() {
        let saved = L10n.lang
        defer { L10n.lang = saved }

        L10n.lang = "zh"
        #expect(L10n.tr("取色") == "取色")
        #expect(L10n.role("背景") == "背景")
        #expect(L10n.translateMenu("Edit") == "编辑")
        #expect(L10n.translateMenu("About 拾色") == "关于拾色")
        #expect(L10n.translateMenu("ColorValue") == "拾色")

        L10n.lang = "en"
        #expect(L10n.tr("取色") == "Pick color")
        #expect(L10n.tr("不存在的键") == "不存在的键")
        #expect(L10n.role("背景") == "Bg")
        #expect(L10n.trf("已填入%@", L10n.tr("主色")) == "Filled Primary")
        #expect(L10n.translateMenu("编辑") == "Edit")
        // 产品名双向映射：动态项与应用名都换语言。
        #expect(L10n.translateMenu("关于拾色") == "About ColorValue")
        #expect(L10n.translateMenu("拾色帮助") == "ColorValue Help")
        #expect(L10n.translateMenu("拾色") == "ColorValue")
        #expect(L10n.translateMenu("未知菜单项") == "未知菜单项")
        // 幂等：英 → 中 → 英往返不漂移。
        #expect(L10n.translateMenu(L10n.translateMenu("Minimize")) == "Minimize")
    }

    @Test("审计 D3：WCAG 说明的字号条件写明常规 / 粗体界限")
    func wcagCopyClarifiesWeight() {
        let saved = L10n.lang
        defer { L10n.lang = saved }
        L10n.lang = "en"
        #expect(L10n.tr("正文（常规 < 18pt 且粗体 < 14pt）")
            == "Body text (regular < 18pt and bold < 14pt)")
        #expect(L10n.tr("大字（常规 ≥ 18pt，或粗体 ≥ 14pt）")
            == "Large text (regular ≥ 18pt or bold ≥ 14pt)")
        // 旧歧义说法不再存在
        #expect(L10n.tr("正文（< 18pt，或 < 14pt 粗体）") == "正文（< 18pt，或 < 14pt 粗体）")
    }

    @Test("英文态下 CSS / Markdown 导出仍为中文（导出不随语言变，HANDOFF §8）")
    func exportsStayChinese() {
        let saved = L10n.lang
        defer { L10n.lang = saved }
        L10n.lang = "en"

        let base = ColorFormat.parseHex("#0A84FF")!
        let scheme = PaletteEngine.deriveScheme(base, .light)
        let style = PaletteEngine.Style.all[0]

        let md = PaletteEngine.markdownList(
            source: .derive, style: style, base: base, scheme: scheme, mode: .light
        )
        #expect(md.contains("| 主背景 |"))
        #expect(!md.contains("Current Pick"))

        let css = PaletteEngine.cssVariables(
            sourceName: PaletteEngine.sourceName(.derive, style: style, base: base),
            light: scheme, dark: PaletteEngine.deriveScheme(base, .dark)
        )
        #expect(css.contains("配色参考"))
        #expect(!css.contains("Palette ·"))
    }
}
