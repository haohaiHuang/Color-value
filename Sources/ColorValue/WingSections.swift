import SwiftUI

// MARK: - ④ 迷你产品界面预览（原型 cr-mini 块，320×132）

/// 外层 bg+hairline 圆角 12、内边距 12；内层 108 高 surface+border、内边距 12/14。
/// 内容：本周数据概览 + 新功能徽标 + 活跃用户说明 + 主/次按钮 + 成功/警告/错误 chips。
struct MiniPreviewSection: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        let scheme = model.currentScheme
        // 主色对表面 < 3:1 时给主按钮补 text 35% 内描边（原型 primaryLow）。
        let primaryLow = Contrast.evaluate(fg: scheme.primary, bg: scheme.surface).ratio < 3

        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(scheme.bg))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color(scheme.border), lineWidth: 1)
                }
            innerCard(scheme, primaryLow: primaryLow)
                .padding(.leading, PanelToken.Space.scale12)
                .padding(.trailing, PanelToken.Space.scale12)
                .padding(.vertical, PanelToken.Space.scale12)
        }
        .frame(height: 132)
        .accessibilityLabel(L10n.tr("迷你产品界面预览"))
    }

    private func innerCard(_ scheme: PaletteEngine.Scheme, primaryLow: Bool) -> some View {
        // 「新功能」标签（PRESETS.md 第 8 节）：底 = Accent 20% + Surface 80%，
        // 字色 = Accent（对底色 < 4.5 时改 mix(Accent, Text, 0.55)）。
        let tagBg = PaletteEngine.mix(scheme.accent, scheme.surface, 0.8)
        let tagInk = Contrast.evaluate(fg: scheme.accent, bg: tagBg).ratio >= 4.5
            ? scheme.accent : PaletteEngine.mix(scheme.accent, scheme.text, 0.55)
        let dark = model.mode == .dark
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L10n.tr("本周数据概览"))
                    .font(PanelToken.Typography.panelTitle)
                    .foregroundStyle(Color(scheme.text))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(L10n.tr("新功能"))
                    .font(PanelToken.Typography.fillButton)
                    .foregroundStyle(Color(tagInk))
                    .padding(.horizontal, PanelToken.Space.scale6)
                    .frame(height: 18)
                    .background(
                        Color(tagBg),
                        in: RoundedRectangle(cornerRadius: 5)
                    )
            }
            .frame(height: 18)

            Text(L10n.tr("活跃用户较上周增长 12%，3 项待处理"))
                .font(PanelToken.Typography.infoPopoverTable)
                .foregroundStyle(Color(scheme.text2))
                .lineLimit(1)
                .padding(.top, PanelToken.Space.scale4)

            Spacer(minLength: 0)

            HStack {
                HStack(spacing: PanelToken.Space.scale6) {
                    Text(L10n.tr("主按钮"))
                        .font(PanelToken.Typography.wingSection)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(Color(scheme.onPrimary))
                        .padding(.horizontal, PanelToken.Space.scale12)
                        .frame(height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(Color(scheme.primary))
                                .overlay {
                                    if primaryLow {
                                        RoundedRectangle(cornerRadius: 7)
                                            .strokeBorder(
                                                Color(scheme.text).opacity(
                                                    PanelToken.Component.miniPreview.primaryRingOpacity
                                                ),
                                                lineWidth: 1
                                            )
                                    }
                                }
                        )
                    Text(L10n.tr("次按钮"))
                        .font(PanelToken.Typography.wingSection)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(Color(scheme.text))
                        .padding(.horizontal, PanelToken.Space.scale12)
                        .frame(height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(Color(scheme.secondary))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 7)
                                        .strokeBorder(Color(scheme.border), lineWidth: 1)
                                }
                        )
                }
                Spacer(minLength: 0)
                HStack(spacing: PanelToken.Space.scale4) {
                    miniChip(L10n.tr("成功"), color: scheme.success, dark: dark)
                    miniChip(L10n.tr("警告"), color: scheme.warning, dark: dark)
                    miniChip(L10n.tr("错误"), color: scheme.danger, dark: dark)
                }
            }
        }
        .padding(PanelToken.Space.scale12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(scheme.surface))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color(scheme.border), lineWidth: 1)
                }
        )
    }

    /// 语义色徽章（PRESETS.md 第 8 节）：无圆点，浅底 12% 明 / 16% 暗。
    private func miniChip(_ title: String, color: ColorFormat.RGB, dark: Bool) -> some View {
        Text(title)
            .font(PanelToken.Typography.fillButton)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Color(color))
            .padding(.horizontal, PanelToken.Space.scale6)
            .frame(height: 18)
            .background(
                Color(color).opacity(
                    dark ? PanelToken.Component.miniPreview.chipBackgroundDarkOpacity
                        : PanelToken.Component.miniPreview.chipBackgroundLightOpacity
                ),
                in: RoundedRectangle(cornerRadius: 4)
            )
    }
}

// MARK: - ⑤ 可读性自检（原型 cr-ins 块，92 高，无卡片）

/// 标题行 + 3 行自检（每行 24、顶部发丝线）：双圆点、比值、AA / AAA 圆徽章。
/// 「在主面板检查」把主文字/背景写入前景与背景两个槽（原型 writeSlots）。
/// 仅作示意，不可展开；比值保留两位，最大 99。
struct ReadabilitySection: View {
    @ObservedObject var model: PanelModel

    private struct CheckRow {
        let label: String
        let fg: ColorFormat.RGB
        /// 该前景实际出现的全部底色（审计 03：正文 / 次文字既画在 bg 也画在卡片 surface）。
        let bgs: [ColorFormat.RGB]
        /// 双圆示意里的底色（取主背景）。
        var bg: ColorFormat.RGB { bgs.first ?? ColorFormat.RGB(0, 0, 0) }
    }

    /// 原型 okC / badC：随配色明暗切换（token: checkPassRGB / checkFailRGB）。
    private var okColor: ColorFormat.RGB {
        model.mode == .dark ? PanelToken.checkPassRGB.dark : PanelToken.checkPassRGB.light
    }

    private var badColor: ColorFormat.RGB {
        model.mode == .dark ? PanelToken.checkFailRGB.dark : PanelToken.checkFailRGB.light
    }

    var body: some View {
        let scheme = model.currentScheme
        let rows = [
            CheckRow(label: L10n.tr("主文字 / 背景·表面"), fg: scheme.text,
                     bgs: [scheme.bg, scheme.surface]),
            CheckRow(label: L10n.tr("次文字 / 背景·表面"), fg: scheme.text2,
                     bgs: [scheme.bg, scheme.surface]),
            CheckRow(label: L10n.tr("按钮文字 / 主色"), fg: scheme.onPrimary,
                     bgs: [scheme.primary])
        ]

        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.tr("可读性自检"))
                .font(PanelToken.Typography.wingSection)
                .kerning(PanelToken.Kern.wingSection)
                .foregroundStyle(PanelToken.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 20)

            ForEach(rows, id: \.label) { row in
                checkRow(row, scheme: scheme)
                    .frame(height: 24)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(PanelToken.hairline)
                            .frame(height: 1)
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func checkRow(_ row: CheckRow, scheme: PaletteEngine.Scheme) -> some View {
        // 取该前景在所有实际底色上的较差比值（卡片不达标也会被识别）。
        let ratio = min(max(PaletteEngine.minRatio(row.fg, over: row.bgs), 0), 99)
        let aaPass = ratio >= Contrast.normalAA
        let aaaPass = ratio >= Contrast.normalAAA

        return HStack(spacing: PanelToken.Space.scale10) {
            // 双圆：背景色圆在左 0、前景色圆在左 8（压上并带展开翼底色 1.5px 环）。
            ZStack(alignment: .topLeading) {
                circle(row.bg, ring: false)
                    .offset(x: 0)
                circle(row.fg, ring: true)
                    .offset(x: PanelToken.Space.scale8)
            }
            .frame(width: 22, height: 14)

            Text(row.label)
                .font(PanelToken.Typography.refNote)
                .foregroundStyle(PanelToken.textSecondary)
                .lineLimit(1)
                // 英文标签更长，压线时缩小而非截断（中文不受影响）。
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            // 整数不带小数（§7.1），其余保留两位。
            Text(ratio == ratio.rounded()
                ? String(format: "%.0f:1", ratio)
                : String(format: "%.2f:1", ratio))
                .font(PanelToken.Typography.checkRatio)
                .foregroundStyle(PanelToken.textPrimary)
                .frame(width: 58, alignment: .trailing)
            grade("AA", pass: aaPass, width: 16)
            grade("AAA", pass: aaaPass, width: 22)
                .padding(.leading, PanelToken.Space.scale4)
        }
        .padding(.leading, 0)
    }

    private func circle(_ color: ColorFormat.RGB, ring: Bool) -> some View {
        Circle()
            .fill(Color(color))
            .frame(width: 14, height: 14)
            .overlay {
                Circle().strokeBorder(PanelToken.hairline, lineWidth: 1)
            }
            .overlay {
                if ring {
                    // 前景色圆带 1.5px 展开翼底色外环，与后面的圆区分。
                    Circle()
                        .strokeBorder(PanelToken.panelBackground, lineWidth: 1.5)
                        .padding(-PanelToken.Component.readabilityCheck.foregroundRing)
                }
            }
    }

    /// AA / AAA：灰字 + 20pt 圆徽章（通过绿底绿叉勾、失败红底红叉）。
    private func grade(_ title: String, pass: Bool, width: CGFloat) -> some View {
        HStack(spacing: PanelToken.Space.scale4) {
            Text(title)
                .font(PanelToken.Typography.valueLabel)
                .foregroundStyle(PanelToken.textSecondary)
                .frame(width: width, alignment: .trailing)
            ZStack {
                Circle()
                    .fill(
                        Color(pass ? okColor : badColor)
                            .opacity(
                                pass ? PanelToken.Component.readabilityCheck.passBadgeOpacity
                                    : PanelToken.Component.readabilityCheck.failBadgeOpacity
                            )
                    )
                Image(systemName: pass ? "checkmark" : "xmark")
                    .font(PanelToken.Typography.iconBadge)
                    .foregroundStyle(Color(pass ? okColor : badColor))
            }
            .frame(width: 20, height: 20)
        }
        .accessibilityLabel(title + L10n.tr(pass ? " 通过" : " 未通过"))
    }
}
