import SwiftUI

/// 对比度行的行内组件（单色块样张 + 等级组），从 `ContrastPanelView` 拆出
/// （type_body_length 上限 350）。三行（对白 / 对黑 / 对背景色）共用。
enum ContrastRowBits {
    /// 样张色块：背景色上放前景色 Aa。
    /// 真机反馈：原先并排的第二个「纯背景色块」没信息量，已删；省下的横向空间给等级组拉开间距。
    static func sample(fg: ColorFormat.RGB, bg: ColorFormat.RGB) -> some View {
        Text("Aa")
            .font(PanelToken.Typography.specimen)
            .foregroundStyle(Color(fg))
            .frame(
                width: PanelToken.Component.contrastPanel.row.sampleSize,
                height: PanelToken.Component.contrastPanel.row.sampleHeight
            )
            .background(
                RoundedRectangle(cornerRadius: PanelToken.Radius.field)
                    .fill(Color(bg))
            )
            .overlay(
                RoundedRectangle(cornerRadius: PanelToken.Radius.field)
                    .strokeBorder(PanelToken.hairline, lineWidth: 1)
            )
    }

    /// 等级组：正文 AA/AAA、大字 AA/AAA、图形 3:1（原型 grades）。
    /// 调用方传入本行比值，阈值判定不再重算（重算曾硬编码白底）。
    /// 三组用 Spacer 撑满整行（真机反馈：删掉纯背景色块后横向空间变大，评价拉开更易读）。
    static func grades(_ ratio: Double) -> some View {
        HStack(alignment: .top, spacing: 0) {
            gradeGroup(
                label: L10n.tr("正文"),
                items: [
                    ("AA", ratio >= Contrast.normalAA),
                    ("AAA", ratio >= Contrast.normalAAA),
                ]
            )
            Spacer(minLength: PanelToken.Space.scale4)
            gradeGroup(
                label: L10n.tr("大字"),
                items: [
                    ("AA", ratio >= Contrast.largeAA),
                    ("AAA", ratio >= Contrast.largeAAA),
                ]
            )
            Spacer(minLength: PanelToken.Space.scale4)
            gradeGroup(
                label: L10n.tr("图形"),
                items: [("3:1", ratio >= Contrast.graphics)]
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func gradeGroup(label: String, items: [(String, Bool)]) -> some View {
        VStack(alignment: .leading, spacing: PanelToken.Space.scale2) {
            Text(label)
                .font(PanelToken.Typography.gradeLabel)
                .foregroundStyle(PanelToken.textTertiary)
            HStack(spacing: PanelToken.Space.scale4) {
                ForEach(items, id: \.0) { name, pass in
                    gradeItem(name: name, pass: pass)
                }
            }
        }
    }

    private static func gradeItem(name: String, pass: Bool) -> some View {
        HStack(spacing: PanelToken.Space.scale2) {
            Text(name)
                .font(PanelToken.Typography.gradeMark)
            Image(systemName: pass ? "checkmark" : "xmark")
                .font(PanelToken.Typography.iconMark)
        }
        .fixedSize()
        .padding(.horizontal, PanelToken.Space.scale4)
        .padding(.vertical, PanelToken.Space.scale2)
        .foregroundStyle(pass ? PanelToken.success : PanelToken.danger)
        .background(pass ? PanelToken.successBadge : PanelToken.dangerBadge, in: Capsule())
        .accessibilityLabel(name + " " + L10n.tr(pass ? "通过" : "未通过"))
    }
}
