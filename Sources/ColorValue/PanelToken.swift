import AppKit
import SwiftUI

/// 设计 token 来源（工作台共同组件以 Studio 定稿为准）：
/// - v1.1 基准：`color-tool-v1.1-design-tokens/tokens/design-tokens.json`（DTCG 655 项，
///   新包已删 `gen_paneltoken_swift.py`，本轮手工对照 `tokens/tokens.css` 落盘），primitive 层值已并入 semantic、
///   palette 层落盘在 PaletteEngine，均不在此重复；6 项 changed 已按 token 值改写。
/// - 既有成员来自 color-contrast-handoff / color-tool-v2-handoff 交接稿。
/// 颜色集中在此处（浅 / 深两套，随系统外观切换）；尺寸 / 间距 / 圆角 / 字号 / 动效
/// 一律引用 token 名，不写死数值（DESIGN-SPEC §1.1），散落的魔法数字一律回这里查。
enum PanelToken {

    // MARK: - 颜色（浅色 / 深色）

    // Studio 定稿的暖灰面板、白色控件与墨色操作。暗色延续原生外观，按相同层级反转。
    static let panelBackground = dynamic("#F7F7F5", "#20201F")
    static let fieldBackground = dynamic("#FFFFFF", "#2C2C2A")
    static let textPrimary = dynamic("#171715", "#FAFAF8")
    static let textSecondary = dynamic("#41403C", "#DDDDD8")
    static let textTertiary = dynamic("#5F5D58", "#B8B7B0")
    static let hairline = dynamic("#1C1B1912", "#FFFFFF1C")
    static let controlEdge = dynamic("#1C1B191B", "#FFFFFF26")
    static let swatchHairline = dynamic("#1C1B1917", "#FFFFFF30")
    static let tipBackground = dynamic("#242422F5", "#41403CFA")
    static let accent = dynamic("#242422", "#F4F4EF")
    static let onAccent = dynamic("#FAFAF8", "#242422")
    static let success = dynamic("#19472F", "#A6E6BF")
    static let successBadge = dynamic("#245A4017", "#88D5A81F")
    static let danger = dynamic("#753812", "#FFCAA5")
    static let dangerBadge = dynamic("#914B1F16", "#FFB17B1F")
    static let invalidBorder = dynamic("#C0372A", "#FF8072")
    static let buttonHover = dynamic("#1C1B190B", "#FFFFFF14")
    static let buttonPressed = dynamic("#1C1B191B", "#FFFFFF24")

    // 展开翼（交接稿 color-tool-v2-handoff §3.3 / §5）
    /// 展开翼外圈 1px 描边（面板投影的 0 0 0 1px 层）。
    static let wingRing = dynamic("#00000014", "#FFFFFF17")
    /// 警示角标底色，固定搭配白字。
    static let warnBadge = plain("#753812")
    /// Toast「撤销」文字（两套同色）。
    static let undoText = plain("#FAFAF8")

    static let popoverHeaderLine = dynamic("0000001A", "FFFFFF24")
    static let tooltipText = dynamic("FFFFFF", "FFFFFF")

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
        static let toast = ShadowSpec(color: ink.opacity(0.28), radius: 9, y: 6)
        static let thumbSV = ShadowSpec(color: ink.opacity(0.20), radius: 3, y: 1)
        static let thumbHue = thumbSV
    }

    // 与 Studio 一致，直接在动态原色上使用黑白中对比度更高的文字。
    static let liveInkDark = Color.black
    static let liveInkLight = Color.white

    static func liveInkIsWhite(_ color: ColorFormat.RGB) -> Bool {
        Contrast.ratio(color, ColorFormat.RGB(255, 255, 255))
            >= Contrast.ratio(color, ColorFormat.RGB(0, 0, 0))
    }

    struct SwatchReadout {
        let foreground: ColorFormat.RGB
        let backing: ColorFormat.RGB?
    }

    static func swatchReadout(_ color: ColorFormat.RGB, minimum: Double = Contrast.normalAAA) -> SwatchReadout {
        let blackInk = ColorFormat.RGB(0, 0, 0)
        let whiteInk = ColorFormat.RGB(255, 255, 255)
        let white = liveInkIsWhite(color)
        let foreground = white ? whiteInk : blackInk
        let backing = Contrast.ratio(color, foreground) < minimum
            ? (white ? blackInk : whiteInk) : nil
        return SwatchReadout(foreground: foreground, backing: backing)
    }

    // MARK: - 常用色与默认值（顺序固定，见交接稿 2.1）

    static let presets: [ColorFormat.RGB] = [
        "#FF453A", "#FF9F0A", "#FFD60A", "#32D74B", "#63E6E2", "#0A84FF",
        "#5E5CE6", "#BF5AF2", "#FF375F", "#8E8E93", "#1D1D1F", "#FFFFFF"
    ].compactMap(ColorFormat.parseHex)

    static let defaultPick = ColorFormat.RGB(0x46, 0x67, 0x88)
    static let defaultFront = defaultPick
    static let defaultBack = ColorFormat.RGB(255, 255, 255)

    // MARK: - 字号与字距

    // 不能叫 `Type`——`foo.Type` 会被 Swift 的 metatype 语法/成员冲突规则拒绝。
    enum Typography {
        static let brand = Font.system(size: 20, design: .serif)
        static let liveLabel = Font.system(size: 13)
        static let liveHex = Font.system(size: 26).monospacedDigit()
        static let sectionTitle = Font.system(size: 13)
        static let pickButton = Font.system(size: 12)
        static let valueLabel = Font.system(size: 12)
        static let contrastNum = Font.system(size: 17).monospacedDigit()
        static let specimen = Font.system(size: 22, design: .serif)
        static let gradeLabel = Font.system(size: 11)
        static let gradeMark = Font.system(size: 11)
        static let rowBgHex = Font.system(size: 12).monospacedDigit()
        // 规范例外：WCAG 样张必须 14pt（正文）/ 18pt（大字），属语义固定值。
        static let sampleBodyRegular = Font.system(size: 14)
        static let sampleBodySemibold = Font.system(size: 14, weight: .semibold)
        static let sampleLargeRegular = Font.system(size: 18)
        static let sampleLargeSemibold = Font.system(size: 18, weight: .semibold)
        static let valueText = Font.system(size: 13)
        static let tip = Font.system(size: 11, weight: .medium)
        // 图标字号也走字阶（SF Symbols 用 font 定尺寸）：全部落在 8 档内，替换原写死的 9/11b/12/13/14。
        static let iconMark = Font.system(size: 9.5, weight: .semibold)
        static let iconCheckbox = Font.system(size: 11, weight: .semibold)
        static let iconBadge = Font.system(size: 12)
        static let iconSmall = Font.system(size: 13)

        // 配色参考展开翼（§5 逐组件字号）
        static let wingSegment = Font.system(size: 12)
        /// 来源行的取色读数。
        static let chipHex = Font.system(size: 11.5).monospacedDigit()
        static let swatchHex = Font.system(size: 11.5)
        static let ladderLabel = Font.system(size: 10.5, weight: .medium)
        static let roleName = Font.system(size: 11.5)
        static let warn = Font.system(size: 9.5, weight: .semibold)
        static let wingSection = Font.system(size: 13)
        static let checkRatio = Font.system(size: 12).monospacedDigit()
        static let exportBtn = Font.system(size: 12.5)

        static let fillButton = Font.system(size: 10.5, weight: .semibold)
        static let infoPopoverTable = Font.system(size: 11)
        static let infoPopoverTitle = Font.system(size: 12, weight: .semibold)
        static let panelTitle = Font.system(size: 13, weight: .semibold)
        static let refNote = Font.system(size: 11.5)
    }

    enum Kern {
        static let liveLabel: CGFloat = 0.13
        static let liveHex: CGFloat = -0.39
        static let valueLabel: CGFloat = 0.12
        static let wingSection: CGFloat = 0.115 // 0.01em × 11.5
        static let swatchHex: CGFloat = 0.105   // 0.01em × 10.5
    }

    // MARK: - 圆角

    enum Radius {
        static let preview: CGFloat = 10
        static let swatch: CGFloat = 12
        static let field: CGFloat = 7
        static let button: CGFloat = 7
        static let pickButton: CGFloat = 6
        static let segment: CGFloat = 8
        static let segmentItem: CGFloat = 6
        static let preset: CGFloat = 6
        static let tag: CGFloat = 5
        /// 源行内联取色 chip（原型 span 12×12、border-radius 3）。
        static let anchor: CGFloat = 3

        static let dropdownTrigger: CGFloat = 7
        static let titleRowButton: CGFloat = 6
    }

    // MARK: - 尺寸

    enum Size {
        static let panelPad: CGFloat = 16
        static let content: CGFloat = 340
        static let previewHeight: CGFloat = 110
        static let titleRow: CGFloat = 32
        static let brandMark: CGFloat = 26
        static let brandTitle: CGFloat = 22
        static let hueTrack: CGFloat = 5
        static let svThumb: CGFloat = 14
        /// 18pt 拖拽区域容纳 16pt 滑块及外环，细轨道仅绘制在中线。
        static let hueHeight: CGFloat = 18
        static let hueThumb: CGFloat = 16
        static let presetGap: CGFloat = 6
        static let valueRow: CGFloat = 32
        /// 真机反馈：格式名缩短（HSB / NSColor / Android）后名称列回收到 64，
        /// 色值区余 ~218pt：HEX / RGB / HSL / OKLCH 完整显示，更长的按 … 截断。
        static let valueLabelWidth: CGFloat = 64
        static let copyButton: CGFloat = 32
        static let badge: CGFloat = 20

        enum attachedPanel {
            static let contrastMinHeight: CGFloat = 460
            static let padding: CGFloat = 16
            static let paletteHeight: CGFloat = 586
            static let width: CGFloat = 352
        }
        enum dropdown {
            static let triggerHeight: CGFloat = 28
        }
        enum infoPopover {
            static let width: CGFloat = 300
        }
        enum mainPanel {
            static let heightFiveRows: CGFloat = 605
            /// 最多勾选色值格式数（= 能塞进固定面板高度的行数，用户新口径）。
            static let maxFormatCount: Int = 5
        /// 内容高下限（可见高再小也不低于此，避免窗口缩到不可用；审计 10 封顶分支）。
        static let minContentHeight: CGFloat = 320
        }
        enum palette {
            static let refNote: CGFloat = 18
        }
    }

    // MARK: - 间距（交接稿 2.4）

    enum Space {
        static let previewPadX: CGFloat = 16
        static let previewPadY: CGFloat = 12
        static let tipPadX: CGFloat = 8
        static let tipPadY: CGFloat = 3
        static let rowGap: CGFloat = 8
        static let fieldPadX: CGFloat = 10

        static let pickerToValues: CGFloat = 16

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
        static let pad: CGFloat = 16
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
        /// 紧凑页签为 Role Colors、Harmony 和明暗切换预留同一行。
        static let segTabPadX: CGFloat = 6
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
        static let warn: CGFloat = 14
        static let warnRing: CGFloat = 1.5
        static let warnOffsetX: CGFloat = 3
        static let warnOffsetY: CGFloat = -7

        // 导出
        static let exportBtn: CGFloat = 32
    }

    // MARK: - v1.1 组件与动效（完整清单见 color-tool-v1.1-design-tokens）

    /// token: motion.*（时长单位为毫秒）
    enum Motion {
        static let easing: [Double] = [0.3, 0.7, 0.2, 1]
        static let presetHoverScale: CGFloat = 1.12
        static let slideOffset: CGFloat = 8
        /// Toast 出现 / 消失上移 6px（交接稿 §5）。
        static let toastSlide: CGFloat = 6
        static let toastFilled: Double = 6000
        static let toastRestoreAll: Double = 1400
        static let toastShort: Double = 1400
    }

    /// token: default.*。pick → defaultPick、customBackground → defaultBack、
    /// presetSwatches → presets（等值映射，DESIGN-SPEC §2）。
    enum Defaults {
        static let enabledFormats: [String] = ["rgb", "hsl", "oklch"]
        static let formatOrder: [String] = ["hex", "rgb", "hsl", "hsb", "oklch", "swiftui", "nscolor", "android"]

        /// 勾选格式的持久化键（task-32 @AppStorage）。
        static let formatsStorageKey = "valueFormats"
    }

    /// token: component.*（亮暗成对折叠为 dynamic；等值引用 semantic/现有成员）
    enum Component {
        enum attachedPanel {
            static let closeButton: CGFloat = 24
            static let gapToMain: CGFloat = 8
        }
        enum contrastPanel {
            /// 前景色 / 背景色设置项与输入框等高。
            enum colorSetting {
                static let swatch: CGFloat = 30
                static let swatchRadius = PanelToken.Radius.field
            }
            /// 新值（包内未列）：顶行 ⓘ / × 图标字号。
            static let iconSize: CGFloat = 14
            static let titleStyle = Font.system(size: 14)
            static let topRow: CGFloat = 28
            enum row {
                static let background = PanelToken.fieldBackground
                static let radius: CGFloat = 10
                static let sampleSize: CGFloat = 40
                static let sampleHeight: CGFloat = 62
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
            static let textStyle = Font.system(size: 12, weight: .medium)
            static let triggerBackground = PanelToken.fieldBackground
            static let triggerBorder = PanelToken.hairline
            static let triggerForeground = PanelToken.textPrimary
            static let triggerHeight: CGFloat = 28
        }
        enum fillButton {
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
            static let height: CGFloat = 18
            static let labelStyle = Font.system(size: 10.5, weight: .semibold)
            static let radius: CGFloat = 5
            static let right: CGFloat = 3
            // 原型 .cz-fill top: 4（短格）/ 6（长格），包内未单列。
            static let topTall: CGFloat = 6
        }
        enum infoPopover {
            static let headerLine = PanelToken.popoverHeaderLine
            static let padding: CGFloat = 12
            static let radius: CGFloat = 10
        }
        enum mainPanel {
            enum livePreview {
                enum HexCopy {
                    /// 焦点环 2px 外偏 2pt（外扩 padding 用）。
                    static let focusRingOutset: CGFloat = 2
                    static let editBorderWidth: CGFloat = 1.5
                    static let radius: CGFloat = 6
                }
            }
            enum picker {
                /// SV / 色相滑块外环：黑白描边线宽（外扩同黑环宽）。
                static let thumbRingWidth: CGFloat = 1
                static let thumbWhiteRingWidth: CGFloat = 2
            }
        }
        enum segmented {
            static let itemRadius = Radius.segmentItem
            static let radius = Radius.segment
        }
        enum settingsWindow {
            static let background = PanelToken.panelBackground
            static let checkbox: CGFloat = 16
            static let checkboxOn = PanelToken.accent
            static let checkboxMark = PanelToken.onAccent
            /// 锁定项（达到上下限）整行降不透明度。
            static let disabledOpacity: CGFloat = 0.55
            static let hintStyle = Font.system(size: 11.5)
            /// 底部「已勾选 n / 8」状态行（规范档 11）。
            static let statusStyle = Font.system(size: 11)
            /// 设置窗口内容高 = 主面板内容高（真机要求两窗等高：同为 605，窗口 633）。
            static let height: CGFloat = PanelToken.Size.mainPanel.heightFiveRows
            static let sectionGap: CGFloat = titleGap * 2
            static let titleGap: CGFloat = 6
            static let rowHeight: CGFloat = 32
            static let rowHover = PanelToken.buttonHover
            static let rowStyle = Font.system(size: 13)
            static let titleBar: CGFloat = 36
            static let titleStyle = Font.system(size: 14)
            static let width: CGFloat = 360
        }
        enum swatch {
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
            static let gap: CGFloat = 6
            static let icon: CGFloat = 16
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
            static let textStyle = Font.system(size: 12, weight: .medium)
            static let undoButtonHeight: CGFloat = 22
            /// 「撤销」悬停底（原型 hover 白 12%）。
            static let undoHoverBackground = plain("FFFFFF1F")
            static let undoForeground = PanelToken.undoText
        }
        /// 配色参考·可读性自检。
        enum readabilityCheck {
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
    /// 仅为不达目标对比度的文字提供衬底，保留实际色块及其布局。
    func swatchReadout(_ color: ColorFormat.RGB, minimum: Double = Contrast.normalAAA) -> some View {
        let style = PanelToken.swatchReadout(color, minimum: minimum)
        return foregroundStyle(Color(style.foreground))
            .background {
                if let backing = style.backing {
                    RoundedRectangle(cornerRadius: PanelToken.Radius.tag)
                        .fill(Color(backing))
                        .padding(.horizontal, -PanelToken.Space.scale2)
                }
            }
    }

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
