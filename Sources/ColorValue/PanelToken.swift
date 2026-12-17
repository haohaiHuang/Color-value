import AppKit
import SwiftUI

/// 设计 token 落盘（两层来源）：
/// - v1.1 基准：`color-tool-v1.1-design-tokens/tokens/design-tokens.json`（DTCG 655 项，
///   新包已删 `gen_paneltoken_swift.py`，本轮手工对照 `tokens/tokens.css` 落盘），primitive 层值已并入 semantic、
///   palette 层落盘在 PaletteEngine，均不在此重复；6 项 changed 已按 token 值改写。
/// - 既有成员来自 color-contrast-handoff / color-tool-v2-handoff 交接稿。
/// 颜色集中在此处（浅 / 深两套，随系统外观切换）；尺寸 / 间距 / 圆角 / 字号 / 动效
/// 一律引用 token 名，不写死数值（DESIGN-SPEC §1.1），散落的魔法数字一律回这里查。
enum PanelToken {

    // MARK: - 颜色（浅色 / 深色）

    static let panelBackground = dynamic("#FFFFFF", "#202022")
    static let fieldBackground = dynamic("#F5F5F7", "#2A2A2D")
    static let textPrimary = dynamic("#1D1D1F", "#F5F5F7")
    // 审计 D1：小字号标签（色值名称 / 等级标签 / 格式说明）对字段底与面板底都要 ≥ 4.5:1；
    // 亮色二级同步加深一档保住「主 > 次 > 三」层级（原 #6E6E73 仅 4.66，三级的 #98989D 2.64 不够）。
    static let textSecondary = dynamic("#5A5A5F", "#A1A1A6")
    static let textTertiary = dynamic("#6E6E73", "#949499")
    static let hairline = dynamic("#0000001A", "#FFFFFF1F")
    static let swatchHairline = dynamic("#0000001F", "#FFFFFF3D")
    static let tipBackground = dynamic("1E1E20F0", "3A3A3CFA")
    static let accent = dynamic("#007AFF", "#0A84FF")
    static let success = dynamic("#1A7F37", "#32D74B")
    static let successBadge = dynamic("#1A7F371F", "#32D74B29")
    static let danger = dynamic("#D1242F", "#FF453A")
    static let dangerBadge = dynamic("#D1242F1A", "#FF453A2E")
    static let invalidBorder = dynamic("#FF453A", "#FF453A")
    static let segmentSelected = dynamic("#FFFFFF", "#FFFFFF29")
    static let buttonHover = dynamic("#0000000D", "#FFFFFF14")
    static let buttonPressed = dynamic("#00000017", "#FFFFFF24")

    // 展开翼（交接稿 color-tool-v2-handoff §3.3 / §5）
    /// 展开翼外圈 1px 描边（面板投影的 0 0 0 1px 层）。
    static let wingRing = dynamic("#00000014", "#FFFFFF17")
    /// ⚠ 角标底色（浅 #9A6700 / 深 #C27A00）。
    static let warnBadge = dynamic("#9A6700", "#C27A00")
    /// Toast「撤销」文字（两套同色）。
    static let undoText = dynamic("#64B5FF", "#64B5FF")

    static let popoverHeaderLine = dynamic("0000001A", "FFFFFF24")
    static let tooltipText = dynamic("FFFFFF", "FFFFFF")

    /// 配色参考·可读性自检徽章色：随**配色明/暗**（model.mode）切换，不随系统外观，
    /// 故用 RGB 对（值与 success / danger 相同；原写散在 WingSections）。
    static let checkPassRGB = (
        light: ColorFormat.RGB(0x1A, 0x7F, 0x37), dark: ColorFormat.RGB(0x32, 0xD7, 0x4B)
    )
    static let checkFailRGB = (
        light: ColorFormat.RGB(0xD1, 0x24, 0x2F), dark: ColorFormat.RGB(0xFF, 0x45, 0x3A)
    )

    /// SwiftUI 阴影（原散落各视图的 `.black.opacity + radius + y` 收此一处；
    /// 设计包只有 CSS 字符串 shadowLight/Dark，这两者是具名阴影的落盘）。
    struct ShadowSpec {
        let color: Color
        let radius: CGFloat
        let y: CGFloat
    }
    enum Shadow {
        static let ink = Color.black
        static let tip = ShadowSpec(color: ink.opacity(0.25), radius: 12, y: 4)
        static let infoPopover = ShadowSpec(color: ink.opacity(0.22), radius: 14, y: 6)
        static let dropdownMenu = ShadowSpec(color: ink.opacity(0.22), radius: 12, y: 8)
        static let dropdownTrigger = ShadowSpec(color: ink.opacity(0.16), radius: 1, y: 1)
        static let segmentSelected = ShadowSpec(color: ink.opacity(0.14), radius: 2, y: 1)
        static let segmentSelectedSoft = ShadowSpec(color: ink.opacity(0.06), radius: 0.5, y: 0)
        static let toast = ShadowSpec(color: ink.opacity(0.28), radius: 9, y: 6)
        static let thumbSV = ShadowSpec(color: ink.opacity(0.35), radius: 5, y: 2)
        static let thumbHue = ShadowSpec(color: ink.opacity(0.3), radius: 5, y: 2)
    }

    /// 实时预览文字自适应：与纯白对比更高时用白（平局取白）。
    /// 实时色卡 / 色块上的对比墨色（深字 / 白字）——原散落的 Color(red: 17/255…) 收此一处。
    static let liveInkDark = Color(red: 17 / 255, green: 17 / 255, blue: 19 / 255)
    static let liveInkLight = Color.white

    static func liveInkIsWhite(_ color: ColorFormat.RGB) -> Bool {
        Contrast.ratio(color, ColorFormat.RGB(255, 255, 255))
            >= Contrast.ratio(color, ColorFormat.RGB(17, 17, 19))
    }

    // MARK: - 常用色与默认值（顺序固定，见交接稿 2.1）

    static let presets: [ColorFormat.RGB] = [
        "#FF453A", "#FF9F0A", "#FFD60A", "#32D74B", "#63E6E2", "#0A84FF",
        "#5E5CE6", "#BF5AF2", "#FF375F", "#8E8E93", "#1D1D1F", "#FFFFFF"
    ].compactMap(ColorFormat.parseHex)

    static let defaultPick = ColorFormat.RGB(0x72, 0x03, 0x16)
    // 对比度面板真机改版（用户口径）：前景色默认纯黑、背景色默认纯白。
    static let defaultFront = ColorFormat.RGB(0, 0, 0)
    static let defaultBack = ColorFormat.RGB(255, 255, 255)

    // MARK: - 字号与字距

    // 不能叫 `Type`——`foo.Type` 会被 Swift 的 metatype 语法/成员冲突规则拒绝。
    enum Typography {
        static let liveLabel = Font.system(size: 11, weight: .semibold)
        static let liveHex = Font.system(size: 32, weight: .semibold, design: .monospaced)
        static let sectionTitle = Font.system(size: 12, weight: .semibold)
        static let pickButton = Font.system(size: 12, weight: .medium)
        static let valueLabel = Font.system(size: 10.5, weight: .semibold, design: .monospaced)
        // task-28 对比度附着面板（原型 contrastRow / grades / sample，包内未单列）
        // 规范收敛：原 15/10 归回 8 档内（13 / 10.5）。
        static let contrastNum = Font.system(size: 13, weight: .semibold, design: .monospaced)
        static let gradeLabel = Font.system(size: 10.5)
        static let gradeMark = Font.system(size: 10.5, weight: .semibold)
        static let rowBgHex = Font.system(size: 12, weight: .medium, design: .monospaced)
        // 规范例外：WCAG 样张必须 14pt（正文）/ 18pt（大字），属语义固定值。
        static let sampleBodyRegular = Font.system(size: 14)
        static let sampleBodySemibold = Font.system(size: 14, weight: .semibold)
        static let sampleLargeRegular = Font.system(size: 18)
        static let sampleLargeSemibold = Font.system(size: 18, weight: .semibold)
        static let valueText = Font.system(size: 12.5, design: .monospaced)
        static let tip = Font.system(size: 11, weight: .medium)
        // 图标字号也走字阶（SF Symbols 用 font 定尺寸）：全部落在 8 档内，替换原写死的 9/11b/12/13/14。
        static let iconMark = Font.system(size: 9.5, weight: .semibold)
        static let iconCheckbox = Font.system(size: 11, weight: .semibold)
        static let iconBadge = Font.system(size: 12)
        static let iconSmall = Font.system(size: 13)

        // 配色参考展开翼（§5 逐组件字号）
        static let wingSegment = Font.system(size: 11.5, weight: .medium)
        /// 源行内联取色 chip 的 #HEX（原型 span：mono 11/600）。
        static let chipHex = Font.system(size: 11, weight: .semibold, design: .monospaced)
        static let swatchHex = Font.system(size: 10.5, weight: .medium, design: .monospaced)
        static let ladderLabel = Font.system(size: 10.5, weight: .medium)
        static let roleName = Font.system(size: 11, weight: .medium)
        static let warn = Font.system(size: 9.5, weight: .semibold)
        static let wingSection = Font.system(size: 11.5, weight: .semibold)
        static let checkRatio = Font.system(size: 12, weight: .semibold, design: .monospaced)
        static let exportBtn = Font.system(size: 12, weight: .medium)

        static let fillButton = Font.system(size: 10.5, weight: .semibold)
        static let infoPopoverTable = Font.system(size: 11)
        static let infoPopoverTitle = Font.system(size: 12, weight: .semibold)
        static let panelTitle = Font.system(size: 13, weight: .semibold)
        static let refNote = Font.system(size: 11.5)

        enum family {
            static let mono: [String] = ["ui-monospace", "SF Mono", "SFMono-Regular", "Menlo"]
            static let sans: [String] = ["-apple-system", "BlinkMacSystemFont", "SF Pro Text", "PingFang SC", "Hiragino Sans GB", "Noto Sans CJK SC", "Noto Sans SC"]
        }

        enum weight {
        static let medium: Font.Weight = .medium
        static let previewTitle: Font.Weight = .semibold
        static let regular: Font.Weight = .regular
        static let semibold: Font.Weight = .semibold
        }
    }

    enum Kern {
        static let liveLabel: CGFloat = 0.22   // 0.02em × 11
        static let liveHex: CGFloat = -0.32    // -0.01em × 32
        static let sectionTitle: CGFloat = 0.12
        static let valueLabel: CGFloat = 0.21  // 0.02em × 10.5
        static let ratio: CGFloat = -0.68      // -0.02em × 34
        static let wingSection: CGFloat = 0.115 // 0.01em × 11.5
        static let swatchHex: CGFloat = 0.105   // 0.01em × 10.5

        static let sectionLabel: CGFloat = 0.115
    }

    // MARK: - 圆角

    enum Radius {
        static let preview: CGFloat = 12
        static let swatch: CGFloat = 12
        static let field: CGFloat = 8
        static let button: CGFloat = 8
        static let pickButton: CGFloat = 6
        static let segment: CGFloat = 7
        static let segmentItem: CGFloat = 5
        static let preset: CGFloat = 6
        static let tag: CGFloat = 5
        /// 高度 18 下胶囊圆角 = 半高（原型 12 高配 6），滑块到两端贴合胶囊头。
        static let hue: CGFloat = 9
        static let menu: CGFloat = 9
        /// 源行内联取色 chip（原型 span 12×12、border-radius 3）。
        static let anchor: CGFloat = 3

        static let checkbox: CGFloat = 4
        static let contrastRow: CGFloat = 10
        static let dropdownTrigger: CGFloat = 7
        static let fillButton: CGFloat = 5
        static let infoPopover: CGFloat = 10
        static let livePreview: CGFloat = 12
        static let menuItem: CGFloat = 5
        static let panel: CGFloat = 16
        static let picker: CGFloat = 12
        static let roleSwatch: CGFloat = 6
        static let settings: CGFloat = 12
        static let settingsRow: CGFloat = 7
        static let svArea: CGFloat = 8
        static let titleRowButton: CGFloat = 6
        static let toast: CGFloat = 15
        static let toastUndo: CGFloat = 11
        static let tooltip: CGFloat = 6
    }

    // MARK: - 尺寸

    enum Size {
        static let panelPad: CGFloat = 16
        static let content: CGFloat = 340
        static let previewHeight: CGFloat = 120
        static let titleRow: CGFloat = 24
        static let pickButtonHeight: CGFloat = 24
        static let pickButtonPadX: CGFloat = 10
        static let pickButtonGap: CGFloat = 5
        static let pickerHeight: CGFloat = 205
        static let pickerPad: CGFloat = 12
        static let svHeight: CGFloat = 96
        static let svThumb: CGFloat = 14
        /// 真机反馈：12 时 16pt 滑块被裁；20 时白环与轨道内边之间看着有缝隙。
        /// 18 = 滑块外径（16 圆 + 上下各 1pt 外环）= 轨道外高；轨道内高 16 正好贴白环外缘。
        static let hueHeight: CGFloat = 18
        static let hueThumb: CGFloat = 16
        static let presetGap: CGFloat = 6
        static let valueRow: CGFloat = 32
        /// 真机反馈：格式名缩短（HSB / NSColor / Android）后名称列回收到 64，
        /// 色值区余 ~218pt：HEX / RGB / HSL / OKLCH 完整显示，更长的按 … 截断。
        static let valueLabelWidth: CGFloat = 64
        static let copyButton: CGFloat = 32
        static let smallButton: CGFloat = 24
        static let fbSwatch: CGFloat = 164
        static let resultMin: CGFloat = 56
        static let badge: CGFloat = 20
        static let gradeLabelWidth: CGFloat = 30
        static let segmentButtonHeight: CGFloat = 20
        static let segmentPadX: CGFloat = 12

        enum attachedPanel {
            static let contentWidth: CGFloat = 320
            static let contrastDefaultHeight: CGFloat = 525
            static let contrastMinHeight: CGFloat = 460
            static let gapToMain: CGFloat = 8
            static let padding: CGFloat = 16
            static let paletteHeight: CGFloat = 586
            static let slideOffset: CGFloat = 8
            static let width: CGFloat = 352
        }
        enum contextMenu {
            static let itemHeight: CGFloat = 26
            static let width: CGFloat = 176
        }
        enum contrast {
            static let currentBar: CGFloat = 32
            static let sampleMinHeight: CGFloat = 68
            static let sampleSwatch: CGFloat = 34
            static let topRow: CGFloat = 28
        }
        enum dropdown {
            static let itemHeight: CGFloat = 26
            static let menuOffset: CGFloat = 4
            static let menuPadding: CGFloat = 4
            static let menuWidth: CGFloat = 132
            static let triggerHeight: CGFloat = 28
        }
        enum fillButton {
            static let height: CGFloat = 18
            static let right: CGFloat = 3
        }
        enum infoButton {
            static let size: CGFloat = 20
        }
        enum infoPopover {
            static let offset: CGFloat = 8
            static let padding: CGFloat = 12
            static let width: CGFloat = 300
        }
        enum input {
            static let height: CGFloat = 32
        }
        enum livePreview {
            static let height: CGFloat = 120
            static let paddingX: CGFloat = 16
            static let paddingY: CGFloat = 12
        }
        enum mainPanel {
            static let contentBase: CGFloat = 413
            static let contentWidth: CGFloat = 340
            static let heightAllRows: CGFloat = 725
            static let heightDefault: CGFloat = 525
            static let heightFiveRows: CGFloat = 605
            /// 最多勾选色值格式数（= 能塞进固定面板高度的行数，用户新口径）。
            static let maxFormatCount: Int = 5
            static let padding: CGFloat = 16
            static let rowOffset: CGFloat = 8
            static let rowStep: CGFloat = 40
            static let valueAreaMin: CGFloat = 112
        /// 内容高下限（可见高再小也不低于此，避免窗口缩到不可用；审计 10 封顶分支）。
        static let minContentHeight: CGFloat = 320
            static let width: CGFloat = 372
        }
        enum modifiedDot {
            static let size: CGFloat = 8
        }
        enum palette {
            static let checkRow: CGFloat = 24
            static let checks: CGFloat = 92
            static let closeButton: CGFloat = 24
            static let exportRow: CGFloat = 32
            static let harmonyRow: CGFloat = 88
            static let harmonySwatch: CGFloat = 72
            static let preview: CGFloat = 132
            static let refNote: CGFloat = 18
            static let roleColumns: CGFloat = 3
            static let roleName: CGFloat = 16
            static let roleSwatch: CGFloat = 24
            static let sourceRow: CGFloat = 28
            static let swatchArea: CGFloat = 184
            static let tintRow: CGFloat = 24
            static let topRow: CGFloat = 28
        }
        enum picker {
            static let height: CGFloat = 205
            static let hueHeight: CGFloat = 18
            static let hueThumb: CGFloat = 16
            static let padding: CGFloat = 12
            static let presetColumns: CGFloat = 12
            static let svHeight: CGFloat = 96
            static let svThumb: CGFloat = 14
        }
        enum settings {
            static let checkbox: CGFloat = 16
            static let nameWidth: CGFloat = 118
            static let reorderButton: CGFloat = 22
            static let row: CGFloat = 32
            static let titleBar: CGFloat = 36
            static let width: CGFloat = 360
        }
        enum titleRowButton {
            static let height: CGFloat = 24
            static let icon: CGFloat = 14
            static let settings: CGFloat = 24
        }
        enum toast {
            static let bottom: CGFloat = 150
            static let height: CGFloat = 30
            static let undoButton: CGFloat = 22
        }
    }

    // MARK: - 间距（交接稿 2.4）

    enum Space {
        /// 通用小间距（保留原名；与刻度 scale8 同值）。
        static let sm: CGFloat = 8
        static let liveToTitle: CGFloat = 16
        static let titleToArea: CGFloat = 8
        static let pickerTop: CGFloat = 8
        static let toDivider: CGFloat = 16
        static let titleToSwatch: CGFloat = 10
        static let swatchToInput: CGFloat = 10
        static let buttonsToLabel: CGFloat = 10
        static let labelToResult: CGFloat = 18
        static let resultToVerdict: CGFloat = 12
        static let verdictPadTop: CGFloat = 10
        static let previewPadX: CGFloat = 16
        static let previewPadY: CGFloat = 12
        static let pickerSVTop: CGFloat = 8
        static let pickerHueTop: CGFloat = 10
        static let gradeGap: CGFloat = 10
        static let tipPadX: CGFloat = 8
        static let tipPadY: CGFloat = 3
        static let columnGap: CGFloat = 12
        static let rowGap: CGFloat = 8
        static let copyGap: CGFloat = 6
        static let buttonGap: CGFloat = 8
        static let fieldPadX: CGFloat = 10

        static let paletteSectionGap: CGFloat = 12
        static let paletteTopToSource: CGFloat = 10
        static let panelPadding: CGFloat = 16
        static let pickerToValues: CGFloat = 8
        static let presetGap: CGFloat = 6
        static let roleCellGap: CGFloat = 8
        static let tintRowGap: CGFloat = 2
        static let titleRowButtonGap: CGFloat = 6
        static let titleToPicker: CGFloat = 8
        static let valueRowGap: CGFloat = 8

        /// 间距刻度（设计包 space.* 去重 7 档）：组件内距 / 行距 / 元素间距
        /// 一律引这组，视图里不再写死数字。
        static let scale2: CGFloat = 2
        static let scale4: CGFloat = 4
        static let scale6: CGFloat = 6
        static let scale8: CGFloat = 8
        static let scale10: CGFloat = 10
        static let scale12: CGFloat = 12
        static let scale16: CGFloat = 16
        /// TipBubble 定位（HEX 上方）；隐藏态下移 3pt。
        static let tipOffsetShown: CGFloat = -26
        static let tipOffsetHidden: CGFloat = -23
    }

    // MARK: - 配色参考展开翼尺寸（交接稿 color-tool-v2-handoff §3 / §5）

    enum Wing {
        static let width: CGFloat = 352
        static let height: CGFloat = 586
        static let pad: CGFloat = 16
        static let content: CGFloat = 320
        /// 贴边阈值 = 352 + 8。
        static let need: CGFloat = 360
        static let radius: CGFloat = 16
        /// 浮层态：相对主面板顶边 184、水平居中内缩 10。
        static let overlayTop: CGFloat = 184
        static let overlayInsetX: CGFloat = 10

        // 纵向骨架
        static let topRow: CGFloat = 28
        static let sourceRow: CGFloat = 28
        static let gapAfterTopRow: CGFloat = 10
        static let gapBetween: CGFloat = 12
        static let swatchArea: CGFloat = 184
        static let preview: CGFloat = 132
        static let checks: CGFloat = 92
        static let exportRow: CGFloat = 32

        // 分段与按钮
        static let segHeight: CGFloat = 24
        static let segPadX: CGFloat = 10
        /// 来源分段内边距（原型 `.cz-srcrow .ct-seg button { padding: 0 9px }`，GUARD 强制生效）。
        static let segSourcePadX: CGFloat = 9
        /// 一级页签与明 / 暗分段内边距（两者均为 `.cz-lg`，GUARD 强制 12px）。
        static let segTabPadX: CGFloat = 12
        /// 和谐页分组：组名行高 + 组名到色块间距（4 组纵向排布）。
        static let harmonyTitle: CGFloat = 18
        static let harmonyTitleGap: CGFloat = 4
        static let close: CGFloat = 24
        /// 源行内联取色 chip：原型 span 12×12（原 28×28 锚点随 row2 一起删）。
        static let anchor: CGFloat = 12

        // 色板格
        static let swatch: CGFloat = 24
        static let roleName: CGFloat = 16
        static let cellGap: CGFloat = 8
        static let ladder: CGFloat = 24
        static let ladderGap: CGFloat = 2
        static let harmony: CGFloat = 72
        static let write: CGFloat = 20
        static let writeInset: CGFloat = 2
        static let writeInsetTall: CGFloat = 4
        static let warn: CGFloat = 14
        static let warnRing: CGFloat = 1.5
        static let warnOffsetX: CGFloat = 3
        static let warnOffsetY: CGFloat = -7

        // 写入菜单
        static let menuW: CGFloat = 124
        static let menuPad: CGFloat = 4
        static let menuHeader: CGFloat = 20
        static let menuItem: CGFloat = 26
        static let menuGap: CGFloat = 4

        // Toast
        static let toastH: CGFloat = 30
        static let toastBottom: CGFloat = 60
        static let toastUndo: CGFloat = 22

        // 迷你产品界面预览

        // 可读性自检
        static let checkRow: CGFloat = 24
        static let checkRatio: CGFloat = 58
        static let inspect: CGFloat = 20

        // 导出
        static let exportBtn: CGFloat = 32
    }

    // MARK: - v1.1 token 落盘（color-tool-v1.1-design-tokens 生成物，勿手改）

    /// token: motion.*（ms 为原值，使用处 ÷1000；prose 项为行为规则记录）
    enum Motion {
        static let buttonPressedScale: CGFloat = 0.95
        static let closeDuration: Double = 160
        static let copiedFeedback: Double = 1400
        static let easing: [Double] = [0.3, 0.7, 0.2, 1]
        static let hoverReveal: Double = 120
        static let livePreviewBackground = "background 80ms linear"
        static let openDuration: Double = 220
        static let presetHoverScale: CGFloat = 1.12
        static let reduceMotion = "系统开启「减弱动态效果」时：只做淡入淡出，位移与高度直接跳到目标值。原型未实现，真机必须实现。"
        static let screenBottomSequence = "靠近屏幕底部需要上移时：先上移（closeDuration），再拉长（openDuration）；收起时先缩回，再在 closeDuration 后回到原位（用户中途拖动过则不回位）。"
        static let slideOffset: CGFloat = 8
        /// Toast 出现 / 消失上移 6px（交接稿 §5）。
        static let toastSlide: CGFloat = 6
        static let swatchPressedScale: CGFloat = 0.98
        static let syncRule = "面板展开 / 收起 / 互斥切换与主面板高度变化同时开始、同时结束；展开用 openDuration，收起与缩回用 closeDuration；主面板顶边固定。"
        static let toastFilled: Double = 6000
        static let toastRestoreAll: Double = 1400
        static let toastShort: Double = 1400
        static let toastTransition: Double = 160
        static let topTransition: Double = 160
    }

    /// token: default.*。pick → defaultPick、customBackground → defaultBack、
    /// presetSwatches → presets（等值映射，DESIGN-SPEC §2）。
    enum Defaults {
        static let enabledFormats: [String] = ["rgb", "hsl", "oklch"]
        static let formatOrder: [String] = ["hex", "rgb", "hsl", "hsb", "oklch", "swiftui", "nscolor", "android"]

        /// 勾选格式的持久化键（task-32 @AppStorage）。
        static let formatsStorageKey = "valueFormats"
        static let paletteSource = "derive"
        static let paletteStyle = "minimal"
        static let paletteTab = "roles"
    }

    /// token: component.*（亮暗成对折叠为 dynamic；等值引用 semantic/现有成员）
    enum Component {
        enum attachedPanel {
            static let background = PanelToken.panelBackground
            static let closeButton: CGFloat = 24
            static let closeMotion = "反向，closeDuration + easing，结束后隐藏。"
            static let gapToMain: CGFloat = 8
            static let heightRule = "H = max(主面板内容高, 当前面板自然高)；对比度自然高 contrastMinHeight，配色参考自然高 paletteHeight；两窗顶边、底边对齐。"
            static let openMotion = "opacity 0→1，从主面板一侧 translateX slideOffset→0，openDuration + easing。"
            static let padding: CGFloat = 16
            static let radius: CGFloat = 16
            static let shadowLight = "0 0 0 1px rgba(0,0,0,0.08), 0 1px 2px rgba(0,0,0,0.05), 0 20px 44px -12px rgba(0,0,0,0.18)"
            static let shadowDark = "0 0 0 1px rgba(255,255,255,0.09), 0 1px 2px rgba(0,0,0,0.4), 0 24px 48px -12px rgba(0,0,0,0.65)"
            static let switchMotion = "互斥切换：同一面板内两层内容交叉淡化（opacity），高度按目标 H 过渡。"
            static let width: CGFloat = 352
        }
        enum contextMenu {
            static let implementation = "真机使用 SwiftUI .contextMenu 系统原生菜单；菜单项：复制 HEX / 用当前取色填入 / 还原此角色。"
            static let itemHeight: CGFloat = 26
            static let radius: CGFloat = 9
            static let width: CGFloat = 176
        }
        enum contrastPanel {
            /// 前景色 / 背景色设置项（真机改版）：24×24 色块、圆角 5。
            enum colorSetting {
                static let swatch: CGFloat = 24
                static let swatchRadius: CGFloat = 5
            }
            static let defaultHeight: CGFloat = 525
            static let fail = PanelToken.danger
            static let invalidInputBorder = PanelToken.invalidBorder
            static let minHeight: CGFloat = 460
            static let pass = PanelToken.success
            /// 新值（包内未列）：顶行 ⓘ / × 图标字号。
            static let iconSize: CGFloat = 14
            static let titleStyle = Font.system(size: 13, weight: .semibold)
            static let topRow: CGFloat = 28
            enum currentBar {
                static let background = PanelToken.fieldBackground
                static let height: CGFloat = 32
            }
            enum row {
                static let background = PanelToken.fieldBackground
                static let radius: CGFloat = 10
                static let sampleSize: CGFloat = 34
            }
            enum sample {
                static let minHeight: CGFloat = 68
            }
        }
        enum dropdown {
            static let checkColor = PanelToken.textPrimary
            static let itemForeground = PanelToken.textPrimary
            static let itemHeight: CGFloat = 26
            static let itemHoverBackground = PanelToken.buttonHover
            static let itemRadius: CGFloat = 5
            static let menuBackground = PanelToken.panelBackground
            /// 新值（包内未列）：下拉内 chevron / 对勾图标字号（原型裸 10）。
            static let iconSize: CGFloat = 10
            static let menuBorder = PanelToken.hairline
            static let menuOffset: CGFloat = 4
            static let menuPadding: CGFloat = 4
            static let menuRadius: CGFloat = 9
            static let menuWidth: CGFloat = 132
            static let placement = "浮层右对齐触发按钮、向下展开；必须完整位于配色参考面板内部，不得越过面板边界。"
            static let textStyle = Font.system(size: 12, weight: .medium)
            static let triggerBackground = PanelToken.fieldBackground
            static let triggerBorder = PanelToken.hairline
            static let triggerForeground = PanelToken.textPrimary
            static let triggerHeight: CGFloat = 28
            static let triggerRadius: CGFloat = 7
        }
        enum fillButton {
            static let background = PanelToken.panelBackground
            /// 焦点环（2px 强调色外框、外偏 2，HANDOFF §4）——审计整改消除裸数字。
            static let focusRingWidth: CGFloat = 2
            static let focusRingOutset: CGFloat = 2
            /// 小按钮反差色（真机改版）：深色块上白底深点、浅色块上深底白点。
            static let chipDark = PanelToken.liveInkDark
            static let chipLight = PanelToken.liveInkLight
            static let chipOpacity: CGFloat = 0.78
            /// 不可操作的「⋯」图标降不透明度。
            static let disabledOpacity: CGFloat = 0.45
            static let chipShadowOpacity: CGFloat = 0.18
            static let chipShadowRadius: CGFloat = 1
            static let chipShadowY: CGFloat = 0.5
            static let chipPadX: CGFloat = 6
            static let disabledForeground = PanelToken.textTertiary
            static let foreground = PanelToken.textPrimary
            static let height: CGFloat = 18
            static let labelStyle = Font.system(size: 10.5, weight: .semibold)
            static let radius: CGFloat = 5
            static let reveal = "仅悬停或键盘聚焦到角色色块时显示（opacity 0→1，hoverReveal）；色阶 / 和谐色块没有此按钮。"
            static let right: CGFloat = 3
            // 原型 .cz-fill top: 4（短格）/ 6（长格），包内未单列。
            static let topShort: CGFloat = 4
            static let topTall: CGFloat = 6
        }
        enum infoPopover {
            static let background = PanelToken.panelBackground
            static let border = PanelToken.hairline
            static let buttonSize: CGFloat = 20
            static let foreground = PanelToken.textPrimary
            static let headerLine = PanelToken.popoverHeaderLine
            static let offset: CGFloat = 8
            static let padding: CGFloat = 12
            static let radius: CGFloat = 10
            static let titleStyle = Font.system(size: 12, weight: .semibold)
            static let tooltipBackground = PanelToken.tipBackground
            static let widthRule = "浮层左右贴所在面板内容区边缘（与内容等宽），不越过面板边界；对比度面板向下展开，配色参考面板向上展开。"
        }
        enum mainPanel {
            static let background = PanelToken.panelBackground
            static let heightDefault: CGFloat = 525
            static let padding: CGFloat = 16
            static let radius: CGFloat = 16
            static let shadowLight = "0 0 0 1px rgba(0,0,0,0.08), 0 1px 2px rgba(0,0,0,0.05), 0 20px 44px -12px rgba(0,0,0,0.18)"
            static let shadowDark = "0 0 0 1px rgba(255,255,255,0.09), 0 1px 2px rgba(0,0,0,0.4), 0 24px 48px -12px rgba(0,0,0,0.65)"
            static let width: CGFloat = 372
            enum extendedArea {
                static let note: CGFloat = 586
            }
            enum livePreview {
                static let hairline = PanelToken.swatchHairline
                static let height: CGFloat = 120
                static let hexStyleKern: CGFloat = -0.32
                static let labelStyle = Font.system(size: 11, weight: .semibold)
                static let labelStyleKern: CGFloat = 0.22
                /// 「实时取色」标签墨色不透明度（原型 color-mix 后的降级）。
                static let labelOpacity: CGFloat = 0.72
                static let paddingX: CGFloat = 16
                static let paddingY: CGFloat = 12
                static let radius: CGFloat = 12
                /// 新包：实时色卡内不再显示 RGB / HSL 角标，只保留左上「实时取色」标签。
                static let tags = "无。实时色卡内不再显示 RGB / HSL 角标，只保留左上「实时取色」标签。"
                enum HexCopy {
                    static let background = Color.clear
                    static let copies = "当前色卡显示的 HEX（悬停预览时为预览色，否则为当前取色）。"
                    static let element = "button"
                    static let focusRing = "键盘聚焦（:focus-visible）时 2px 强调色描边，外偏 2px，与其他按钮一致。"
                    static let focusRingColor = PanelToken.accent
                    /// 焦点环 2px 外偏 2pt（外扩 padding 用）。
                    static let focusRingOutset: CGFloat = 2
                    static let editBorderWidth: CGFloat = 1.5
                    static let radius: CGFloat = 6
                    /// tooltip「修改色值」/ 无障碍名「修改色值 %@」为可翻译文案，按惯例接 L10n；
                    /// 编辑态描边宽 1.5pt（非法红边 / 正常强调色同宽）。
                    static let tooltipPlacement = "tooltip 位于 HEX 上方 7px，左边缘与 HEX 左边缘对齐，保证不超出实时色卡；样式沿用 .ct-tip。"
                }
            }
            enum picker {
                static let background = PanelToken.fieldBackground
                static let border = PanelToken.hairline
                static let gapAbove: CGFloat = 8
                static let height: CGFloat = 205
                static let padding: CGFloat = 12
                static let radius: CGFloat = 12
                /// SV / 色相滑块外环：黑白描边线宽（外扩同黑环宽）。
                static let thumbRingWidth: CGFloat = 1
                static let thumbWhiteRingWidth: CGFloat = 2
            }
            enum titleRow {
                static let gapAbove: CGFloat = 16
                static let height: CGFloat = 24
                static let titleColor = PanelToken.textSecondary
                static let titleStyle = Font.system(size: 12, weight: .semibold)
                static let titleStyleKern: CGFloat = 0.12
            }
            enum valueArea {
                static let copyButton: CGFloat = 32
                static let fieldBackground = PanelToken.fieldBackground
                static let labelColor = PanelToken.textTertiary
                static let labelWidth: CGFloat = 48
                static let overflow = "单行显示，超出宽度省略号截断（white-space: nowrap; overflow: hidden; text-overflow: ellipsis）；复制内容始终是完整写法。"
                static let rowGap: CGFloat = 8
                static let rowHeight: CGFloat = 32
                static let layout = "色值行全宽排列（行 + 行尾复制按钮），左侧不再有 72px 当前取色色块；色值区高度仍为 max(valueAreaMin, rowStep × n − rowOffset)，主面板高度不变。"
                static let valueColor = PanelToken.textPrimary
                }
        }
        enum palettePanel {
            static let checks: CGFloat = 92
            static let exportRow: CGFloat = 32
            static let height: CGFloat = 586
            static let preview: CGFloat = 132
            static let sectionGap: CGFloat = 12
            static let sectionLabelStyleKern: CGFloat = 0.115
            static let sourceRow: CGFloat = 28
            static let swatchArea: CGFloat = 184
            static let topRow: CGFloat = 28
        }
        enum segmented {
            static let background = PanelToken.fieldBackground
            static let foreground = PanelToken.textSecondary
            static let itemHeightLarge: CGFloat = 28
            static let itemRadius: CGFloat = 5
            static let radius: CGFloat = 7
            static let selectedBackground = PanelToken.segmentSelected
            static let selectedForeground = PanelToken.textPrimary
        }
        enum settingsWindow {
            static let background = PanelToken.panelBackground
            static let checkbox: CGFloat = 16
            static let checkboxOn = PanelToken.accent
            static let checkboxMark = plain("FFFFFF")
            /// 锁定项（达到上下限）整行降不透明度。
            static let disabledOpacity: CGFloat = 0.55
            static let hintStyle = Font.system(size: 11.5)
            /// 底部「已勾选 n / 8」状态行（规范档 11）。
            static let statusStyle = Font.system(size: 11)
            /// 设置窗口内容高 = 主面板内容高（真机要求两窗等高：同为 605，窗口 633）。
            static let height: CGFloat = PanelToken.Size.mainPanel.heightFiveRows
            static let implementation = "真机用 SwiftUI Settings 场景（⌘,）+ 标题行 SettingsLink；原型里画在主面板左侧只是示意。"
            static let minEnabled: CGFloat = 1
            static let radius: CGFloat = 12
            static let reorderButton: CGFloat = 22
            /// 真机反馈（间距规范）：标题→设置项 6；设置项组之间 ≥ 2×（现用 28）。
            static let sectionGap: CGFloat = 28
            static let titleGap: CGFloat = 6
            static let rowHeight: CGFloat = 32
            static let rowHover = PanelToken.buttonHover
            static let rowStyle = Font.system(size: 12.5, weight: .medium)
            static let titleBar: CGFloat = 36
            static let titleStyle = Font.system(size: 13, weight: .semibold)
            static let width: CGFloat = 360
        }
        enum swatch {
            static let hairline = PanelToken.swatchHairline
            static let harmonyHeight: CGFloat = 72
            static let hexStyleKern: CGFloat = 0.105
            static let inkRule = "色块上文字取 #FFFFFF 与 #111113 中对比度更高者（平局取白）。"
            static let nameColor = PanelToken.textSecondary
            static let nameHeight: CGFloat = 16
            /// 色阶块内联角色名（在白/深墨色上再降一档）。
            static let ladderLabelOpacity: CGFloat = 0.78
            static let pressedScale: CGFloat = 0.98
            static let radius: CGFloat = 6
            static let roleHeight: CGFloat = 24
            static let tintHeight: CGFloat = 24
            static let warnRule = "仅角色配色页的 Primary：Primary 对 Bg 对比度 < 3:1 时显示「⚠ {比值}:1」。"
            enum modifiedDot {
                static let color = PanelToken.accent
                static let ring = PanelToken.panelBackground
                static let size: CGFloat = 8
                /// 原型 `.cz-dot` top/right -3 外探，包内未单列 token。
                static let offset: CGFloat = 3
                /// 原型 `.cz-dot` box-shadow 0 0 0 1.5px var(--elev)。
                static let strokeWidth: CGFloat = 1.5
            }
            enum warnBadge {
                static let foreground = plain("FFFFFF")
            }
        }
        enum titleRowButton {
            static let a11y = "每个按钮保留 aria-label = 名称；对比度 / 配色参考 / 设置带 aria-pressed（打开为 true）；tooltip 文字与 aria-label 相同。"
            static let activeBackground = PanelToken.segmentSelected
            static let activeForeground = PanelToken.textPrimary
            static let background = PanelToken.fieldBackground
            static let border = PanelToken.hairline
            static let focusRing = PanelToken.accent
            static let foreground = PanelToken.textSecondary
            static let gap: CGFloat = 6
            static let height: CGFloat = 24
            static let hoverBackground = PanelToken.buttonHover
            static let hoverForeground = PanelToken.textPrimary
            static let icon: CGFloat = 14
            static let icons = "{'contrast': '半填充圆（对比度）', 'palette': '调色板', 'pick': '吸管', 'settings': '齿轮'}"
            static let label = "无。标题行按钮只显示图标，任何语言下都不在按钮内渲染文字标签；名称只通过 aria-label 与 tooltip 提供。"
            static let pickForeground = PanelToken.accent
            static let pressedBackground = PanelToken.buttonPressed
            static let pressedScale: CGFloat = 0.95
            static let radius: CGFloat = 6
            static let settingsSize: CGFloat = 24
            static let tooltip = "悬停与键盘聚焦（:focus-visible）时在按钮上方显示名称：对比度 / 配色参考 / 取色 / 设置（英文 Contrast / Color palette / Pick color / Settings）；样式沿用 .ct-tip，位于按钮上方 7px。"
            static let tooltipEndPlacement = "最右侧「设置」按钮的 tooltip 右对齐：右边缘在按钮右边缘外 4px，避免被主面板 overflow: hidden 裁切。"
            static let width: CGFloat = 24
        }
        /// 色值行尾复制按钮（32×32，图标 16）。
        enum copyButton {
            static let iconSize: CGFloat = 16
        }
        enum undoToast {
            static let background = PanelToken.tipBackground
            static let bottom: CGFloat = 150
            static let foreground = PanelToken.tooltipText
            static let height: CGFloat = 30
            static let motion = "出现 / 消失：opacity + 上移 6px，toastTransition；必须完整位于配色参考面板内部。"
            static let radius: CGFloat = 15
            static let textStyle = Font.system(size: 12, weight: .medium)
            static let undoButtonHeight: CGFloat = 22
            static let undoButtonRadius: CGFloat = 11
            /// 「撤销」悬停底（原型 hover 白 12%）。
            static let undoHoverBackground = plain("FFFFFF1F")
            static let undoForeground = PanelToken.undoText
        }
        /// 配色参考·可读性自检（AA/AAA 圆徽章底不透明度）。
        enum readabilityCheck {
            static let passBadgeOpacity: CGFloat = 0.12
            static let failBadgeOpacity: CGFloat = 0.10
            /// 前景色圆外环线宽（外扩同值）。
            static let foregroundRing: CGFloat = 1.5
        }
        /// 配色参考的迷你产品界面预览（原型 cr-mini）：仅收颜色相关，尺寸/字阶尚未 token 化。
        enum miniPreview {
            /// 主色对表面 < 3:1 时主按钮补的 text 内描边。
            static let primaryRingOpacity: CGFloat = 0.35
            /// 语义色徽章底：明 12% / 暗 16%。
            static let chipBackgroundLightOpacity: CGFloat = 0.12
            static let chipBackgroundDarkOpacity: CGFloat = 0.16
        }
    }
}

// MARK: - 辅助

extension Color {
    init(_ rgb: ColorFormat.RGB) {
        self.init(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255)
    }

    init(_ hsv: ColorFormat.HSV) {
        self.init(ColorFormat.rgb(hsv))
    }
}

extension View {
    /// 套用 `PanelToken.Shadow` 具名阴影。
    func tokenShadow(_ spec: PanelToken.ShadowSpec) -> some View {
        shadow(color: spec.color, radius: spec.radius, y: spec.y)
    }
}

extension PanelToken {
    /// `RRGGBB` 或 `RRGGBBAA`，跟随系统外观在浅 / 深两套取值间切换。
    /// 单一颜色 token（无亮暗成对）。
    static func plain(_ hex: String) -> Color {
        Color(nsColor: NSColor(hex: hex) ?? .controlTextColor)
    }

    private static func dynamic(_ light: String, _ dark: String) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(hex: hex) ?? .controlTextColor
        })
    }
}

private extension NSColor {
    convenience init?(hex: String) {
        // scanHexInt64 不跳过 `#` 前缀，必须先剥掉，否则整条链回退 controlTextColor（全黑）。
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        var value: UInt64 = 0
        guard Scanner(string: digits).scanHexInt64(&value) else { return nil }
        let hasAlpha = digits.count == 8
        let divisor: CGFloat = 255
        let red = CGFloat((value >> (hasAlpha ? 24 : 16)) & 0xFF) / divisor
        let green = CGFloat((value >> (hasAlpha ? 16 : 8)) & 0xFF) / divisor
        let blue = CGFloat((value >> (hasAlpha ? 8 : 0)) & 0xFF) / divisor
        let alpha: CGFloat = hasAlpha ? CGFloat(value & 0xFF) / divisor : 1
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
}
