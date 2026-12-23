import Foundation

/// 界面语言（task-23）：默认中文，「设置 → 语言」可切英文。
/// 约定：以**中文原文为 key** 查英文表，`tr()` 在中文态原样返回——
/// 因此默认态下所有既有文案与测试不受影响。
/// 只翻译界面：CSS / Markdown 导出内容、色值数据不随语言变。
enum L10n {
    /// 当前语言 zh / en。**仅主线程读写**（视图 body、MenuController、
    /// StatusToggle 均在 MainActor），故用 nonisolated(unsafe) 绕过静态检查。
    nonisolated(unsafe) static var lang: String = UserDefaults.standard.string(forKey: "language") ?? "zh"

    static func tr(_ zh: String) -> String {
        guard lang == "en" else { return zh }
        return en[zh] ?? zh
    }

    /// 带变量文案：`trf("已填入%@", role)`，格式串本身也走翻译。
    static func trf(_ zhFormat: String, _ args: CVarArg...) -> String {
        String(format: tr(zhFormat), arguments: args)
    }

    /// 角色格短名专用（与取色目标的「背景」等键冲突，单独一表）。
    static func role(_ zh: String) -> String {
        guard lang == "en" else { return zh }
        return roleEn[zh] ?? zh
    }

    // MARK: - 中文 → 英文（界面 + 主菜单中文标题）

    static let en: [String: String] = [
        // 主面板
        "当前取色": "Current Color",
        // main.pick 表值「Pick color」（copy-zh-en §12 标题行；§10 以表为准）；
        // 对比度面板〔取色〕按钮 help 同键，语义一致。
        "取色": "Pick color",
        "对比度": "Contrast",
        "配色参考": "Color palette",
        "前景": "Foreground",
        "背景": "Background",
        "前景 / 背景": "Foreground / Background",
        "实时取色": "Live Pick",
        "互换前景与背景": "Swap foreground and background",
        "填入当前取色": "Fill from current pick",
        "复制色值": "Copy color value",
        "复制 %@": "Copy %@",
        "复制 HEX": "Copy HEX",
        "修改色值": "Edit color value",
        "修改色值 %@": "Edit color value %@",
        "Front · 前景": "Foreground",
        "Background · 背景": "Background",
        "已复制": "Copied",
        "已复制 ✓": "Copied ✓",
        "通过": "Pass",
        "未通过": "Fail",
        " 通过": " passed",
        " 未通过": " failed",
        "前景与背景": "foreground & background",
        "%@ %@，单击复制": "%@ %@, click to copy",
        "撤销": "Undo",
        "已撤销": "Undone",
        "已回退一步": "Stepped back",
        // S7 填入 / 还原（copy-zh-en palette.fill.* / toast.*）
        "已填入%@": "Filled %@",
        "已还原%@": "Restored %@",
        "已还原全部": "Restored All",
        "填入": "Fill",
        "填入 %@": "Fill %@",
        "用当前取色 %@ 填入「%@」": "Fill “%2$@” with current color %1$@",
        "该角色即当前取色，无需填入": "This role is the current color; nothing to fill",
        "用当前取色填入": "Fill with Current Color",
        "恢复默认": "Restore Default",
        "色块操作 %@": "Swatch actions %@",
        "还原此角色": "Restore This Role",
        "已修改": "Modified",
        "迷你产品界面预览": "Mini product preview",
        // WCAG 四档评价
        "WCAG 评价：达到 AAA 级（≥ 7:1），正文与小字均清晰易读":
            "WCAG verdict: AAA (≥ 7:1) — clear for body and small text",
        "WCAG 评价：通过 AA 级（≥ 4.5:1），未达 AAA，建议加深对比":
            "WCAG verdict: AA (≥ 4.5:1) passed — aim higher for AAA",
        "WCAG 评价：未达 AA 级（< 4.5:1），仅大字尚可，建议加深对比":
            "WCAG verdict: below AA (< 4.5:1) — increase contrast",
        "WCAG 评价：未通过（< 3:1），对比不足，请调整配色":
            "WCAG verdict: failed (< 3:1) — adjust the palette",
        // 对比度附着面板（task-28，copy-zh-en contrast.* / info.*）
        "对比度检查": "Contrast Check",
        "对白": "On White",
        "对黑": "On Black",
        "对背景色": "On Background",
        "前景色": "Foreground",
        "背景色": "Background",
        "前景色 HEX": "Foreground HEX",
        "背景色 HEX": "Background HEX",
        "用当前取色": "Use Current Color",
        "关闭面板": "Close Panel",
        "正文": "Body",
        "大字": "Large",
        "图形": "UI",
        "大字样张": "Large text",
        "正文样张": "Body text",
        "WCAG 标准说明": "About WCAG standards",
        "AA / AAA：WCAG 对比度等级，点击查看标准表":
            "AA / AAA: WCAG contrast levels. Click to see the standards table.",
        "WCAG 对比度标准": "WCAG Contrast Standards",
        // 审计 D3：原文「< 18pt，或 < 14pt 粗体」可被读成 16pt 粗体也算正文；改为明示常规/粗体界限。
        "正文（常规 < 18pt 且粗体 < 14pt）": "Body text (regular < 18pt and bold < 14pt)",
        "大字（常规 ≥ 18pt，或粗体 ≥ 14pt）": "Large text (regular ≥ 18pt or bold ≥ 14pt)",
        "UI 组件、图形（图标、输入框边框、焦点环）":
            "UI components & graphics (icons, input borders, focus rings)",
        "WCAG 2.x 是网页和 App 无障碍的通用标准。AA 是大多数产品的合格线，AAA 是更严格的增强级。":
            "WCAG 2.x is the common accessibility standard for the web and apps. "
            + "AA is the passing bar for most products; AAA is the stricter enhanced level.",
        // 展开翼（S3 页签 / 来源 / 风格下拉，copy-zh-en palette.*）
        "从当前取色衍生": "Current",
        "通用预设": "Preset",
        "角色配色": "Role Colors",
        "色阶": "Tints",
        "和谐": "Harmony",
        "明": "Light",
        "暗": "Dark",
        "风格：%@": "Style: %@",
        "还原全部": "Restore All",
        "基于当前取色 %@ 的参考色，不影响角色配色":
            "Reference colors based on current color %@; does not affect role colors",
        "可读性自检": "Readability Check",
        "复制 CSS 变量": "Copy CSS variables",
        "复制角色清单": "Copy role list",
        "主文字 / 背景·表面": "Text / Bg·Surface",
        "次文字 / 背景·表面": "Text 2 / Bg·Surface",
        "按钮文字 / 主色": "On Primary / Primary",
        "收起配色参考": "Collapse palette wing",
        "配色参考展开翼": "Palette reference wing",
        // 迷你预览
        "本周数据概览": "Weekly overview",
        "活跃用户较上周增长 12%，3 项待处理": "Active users +12% WoW · 3 items pending",
        "新功能": "New",
        "主按钮": "Primary",
        "次按钮": "Secondary",
        "成功": "Success",
        "警告": "Warning",
        "错误": "Danger",
        // 风格名（仅界面；导出保持中文）
        "极简中性": "Minimal",
        "科技 SaaS": "Tech SaaS",
        "暖色内容": "Warm",
        "暗夜深色": "Night",
        "自然清新": "Nature",
        // 阶梯 / 和谐
        "向白 80%": "Toward white 80%",
        "向白 60%": "Toward white 60%",
        "向白 35%": "Toward white 35%",
        "基准": "Base",
        "向黑 25%": "Toward black 25%",
        "向黑 45%": "Toward black 45%",
        "向黑 65%": "Toward black 65%",
        "近似色": "Analogous",
        "互补色": "Complementary",
        "分裂互补色": "Split-complementary",
        "三色": "Triadic",
        // 顶栏状态项 / 设置
        "左键收起 / 显示，右键退出": "Click: hide/show · Right-click: settings & quit",
        "退出拾色": "Quit ColorValue",
        "设置": "Settings",
        "外观": "Appearance",
        "跟随系统": "System",
        "亮色": "Light",
        "暗色": "Dark",
        "语言": "Language",
        "启动时打开": "Open at launch",
        "打开 Studio": "Open Studio",
        "拾色": "ColorValue",
        // 主菜单（系统语言为英文时归一）
        "文件": "File",
        "编辑": "Edit",
        "窗口": "Window",
        "帮助": "Help",
        "显示": "View",
        "新建窗口": "New Window",
        "关闭": "Close",
        "关闭全部": "Close All",
        "服务": "Services",
        "联系人…": "Contact…", "密码…": "Passwords…", "信用卡…": "Credit Card…",
        "开始听写…": "Start Dictation…",
        "表情与符号": "Emoji & Symbols",
        "切换侧栏": "Toggle Sidebar",
        "自动填充": "AutoFill",
        "设置…": "Settings…",
        "重做": "Redo",
        "剪切": "Cut",
        "复制": "Copy",
        "粘贴": "Paste",
        "全选": "Select All",
        "删除": "Delete",
        "关闭窗口": "Close Window",
        "最小化": "Minimize",
        "缩放": "Zoom",
        "将所有窗口置于前台": "Bring All to Front",
        "进入全屏": "Enter Full Screen",
        "退出全屏": "Exit Full Screen",
        "隐藏其他": "Hide Others",
        "显示全部": "Show All",
        "关于": "About",
        "隐藏": "Hide",
        "退出": "Quit",
        "通过 / 未通过": "Pass / Fail",
        "场景": "Context",
        "明 / 暗": "Light / Dark",
        // 格式名不翻译（settings.format.*，formatName 走 L10n 保表行接入）
        // 角色全名（role.surface / role.secondary 表行；调用方按全名查）
        "卡片表面": "Surface",
        "次要按钮底色": "Secondary",
        "边框": "Border",
        "主色": "Primary",
        "辅助色": "Accent",
        "主文字": "Text",
        "次文字": "Text 2",
        "按钮文字": "On Primary",
        // 设置窗口（task-32 S8，copy-zh-en settings.*）
        "色值格式": "Color Value Formats",
        "网页与设计稿通用": "Web & design specs",
        "屏幕显示与前端样式": "Screen & front-end CSS",
        "调色与色相调整": "Hue & tone tweaks",
        "设计软件取色": "Design tools",
        "现代 CSS 感知色空间": "Modern CSS color space",
        "SwiftUI 代码直接使用": "SwiftUI code directly",
        "AppKit / UIKit 原生色值": "AppKit / UIKit native",
        "Android 资源色值": "Android resources",
        "勾选主面板显示的色值行。至少保留 1 项，最多 5 项。":
            "Choose which color value rows appear in the main panel. Keep 1 to 5.",
        "已勾选": "Selected",
        "未勾选": "Not selected",
        "常用色 %@": "Preset %@",
        "至少保留 1 项": "Keep at least one",
        "最多勾选 %@ 项": "Up to %@ formats",
        "已勾选 %@ / 8": "%@ of 8 selected",
        "关闭设置": "Close Settings",
        // Studio 照片处理错误，在展示时按当前语言翻译。
        "无法读取这张照片，请换一张图片。": "Couldn't read this photo. Try another image.",
        "无法生成试色图。": "Couldn't create the color preview.",
        "无法创建 PNG。": "Couldn't create the PNG.",
        "无法导出试色结果。": "Couldn't export the color result.",
        "这里是透明区域，请点在物体上。": "This area is transparent. Click on an object.",
        "请在选区起点以外的位置排除误选。": "Choose an exclusion point outside the selection's starting point.",
        "模型下载未完成，请检查网络后重新点选物体。": "The model didn't finish downloading. Check your connection and try the object again.",
        "系统模型仍未就绪，请稍后重试。": "The system model isn't ready yet. Try again shortly.",
        "请换个位置点选。": "Try selecting a different spot.",
        "选区未覆盖落点，请点在物体内部。": "The selection missed the clicked point. Click inside the object.",
        "无法读取 Vision 选区。": "Couldn't read the Vision selection.",
        "选区为空。": "The selection is empty.",
        "暂不支持此 Vision 选区格式。": "This Vision selection format isn't supported.",
        "无法载入换色算法。": "Couldn't load the recoloring algorithm.",
        "无法初始化试色工具。": "Couldn't initialize the color tool.",
        "无法重建试色结果。": "Couldn't rebuild the color result.",
        "无法载入选区算法。": "Couldn't load the selection algorithm.",
        "无法载入图像数据。": "Couldn't load the image data.",
        "无法生成选区数据。": "Couldn't create the selection data.",
        "试色失败，请重新点选。": "Coloring failed. Select the object again.",
        "这个选区已添加 10 个排除点，请先撤销一个排除点。": "This selection has 10 exclusion points. Undo one before adding another.",
        "请输入六位 HEX 色值，例如 386DA0。": "Enter a six-digit HEX color, such as 386DA0.",
        "无法创建预览。": "Couldn't create the preview.",
        "无法生成预览。": "Couldn't render the preview.",
        "没有这张样片。": "This sample photo is unavailable.",
        "无法读取图片。": "Couldn't read the image."
    ]

    /// 角色格短名（与取色目标的「背景 → Background」区分：角色用 Bg）。
    static let roleEn: [String: String] = [
        "背景": "Bg",
        "表面": "Surface",
        "边框": "Border",
        "主色": "Primary",
        "次按钮底色": "Secondary",
        "辅助色": "Accent",
        "主文字": "Text",
        "次文字": "Text 2",
        "按钮文字": "On Primary",
        "成功": "Success",
        "警告": "Warning",
        "错误": "Danger"
    ]

    /// 系统菜单英文标题 → 中文（先把菜单归一到中文，再按当前语言输出）。
    static let menuEn2zh: [String: String] = [
        "File": "文件", "Edit": "编辑", "Window": "窗口", "Help": "帮助", "View": "显示",
        "Settings…": "设置…", "Undo": "撤销", "Redo": "重做", "Cut": "剪切",
        "Copy": "复制", "Paste": "粘贴", "Select All": "全选", "Delete": "删除",
        "Close Window": "关闭窗口", "Close": "关闭", "Close All": "关闭全部",
        "New Window": "新建窗口", "Services": "服务",
        "Minimize": "最小化", "Zoom": "缩放",
        "Bring All to Front": "将所有窗口置于前台",
        "Enter Full Screen": "进入全屏", "Exit Full Screen": "退出全屏",
        "Hide Others": "隐藏其他", "Show All": "显示全部",
        "Start Dictation…": "开始听写…", "Emoji & Symbols": "表情与符号",
        "Toggle Sidebar": "切换侧栏", "AutoFill": "自动填充",
        "Contact…": "联系人…", "Passwords…": "密码…", "Credit Card…": "信用卡…"
    ]

    /// 带应用名的动态标题：前缀 / 后缀对（先匹配多词，再匹配单词）。
    /// 归一方向 en→zh。
    static let menuPrefixEn2Zh: [(String, String)] = [
        ("About ", "关于"), ("Hide Others", "隐藏其他"), ("Show All", "显示全部"),
        ("Hide ", "隐藏"), ("Quit ", "退出")
    ]
    /// zh→en 输出方向（中文系统菜单形如「关于拾色」「退出拾色」，无空格）。
    static let menuPrefixZh2En: [(String, String)] = [
        ("关于", "About "), ("隐藏其他", "Hide Others"), ("显示全部", "Show All"),
        ("隐藏", "Hide "), ("退出", "Quit ")
    ]

    /// 主菜单标题翻译：先归一到中文，再按当前语言输出。
    /// 产品名（拾色 / ColorValue）双向映射：应用菜单、窗口列表、
    /// 「关于/退出/…帮助」动态项都要跟着语言走（task-23 ⑤）。
    static func translateMenu(_ title: String) -> String {
        if title == "拾色" || title == "ColorValue" {
            return lang == "en" ? "ColorValue" : "拾色"
        }
        var zh = title
        if let mapped = menuEn2zh[title] {
            zh = mapped
        } else {
            for (en, cn) in menuPrefixEn2Zh where title.hasPrefix(en) {
                zh = cn + title.dropFirst(en.count)
                break
            }
            if zh == title, title.hasSuffix(" Help") {
                zh = String(title.dropLast(" Help".count)) + "帮助"
            }
        }
        // 英文输入里的产品名先归一（"About ColorValue" → "关于拾色"）。
        zh = zh.replacingOccurrences(of: "ColorValue", with: "拾色")
        guard lang == "en" else { return zh }
        if let en = en[zh] { return en }
        for (cn, en) in menuPrefixZh2En where zh.hasPrefix(cn) {
            let rest = zh.dropFirst(cn.count)
                .replacingOccurrences(of: "拾色", with: "ColorValue")
            return en + rest
        }
        if zh.hasSuffix("帮助") {
            let name = String(zh.dropLast("帮助".count))
                .replacingOccurrences(of: "拾色", with: "ColorValue")
            return name + " Help"
        }
        return zh
    }
}
