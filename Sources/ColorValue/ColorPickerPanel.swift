import SwiftUI

/// §2.2 调色器（原型 picker 区）：SV 色板 + 色相条 + 12 常用色。
/// 固定高 205、内边距 12；**常驻显示、只编辑当前取色**。
/// 头部已精简（task-27 三轮验收反馈）：模式分段与顶端 hex 均删——
/// hex 与顶部实时色卡大字重复，毫无意义（用户原话）。
struct ColorPickerPanel: View {
    let targetColor: ColorFormat.RGB
    let onSetColor: (ColorFormat.RGB) -> Void
    @Binding var hoverPreset: ColorFormat.RGB?

    /// 调色器记住的色相（审计 05）：白 / 灰 / 黑色相丢失、359.99° 量化成纯红时沿用，
    /// 只有 RGB 真的换了色相（外部采样 / 预设）才由 `resolvedHue` 丢弃。
    @State private var pendingHue: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            svArea
                .padding(.top, PanelToken.Space.pickerSVTop)
            hueArea
                .padding(.top, PanelToken.Space.pickerHueTop)

            Spacer(minLength: 0)

            presetGrid
                .onDisappear { hoverPreset = nil }
        }
        .padding(PanelToken.Size.pickerPad)
        .frame(height: PanelToken.Size.pickerHeight)
        .frame(maxWidth: .infinity)
        .background(
            PanelToken.fieldBackground,
            in: RoundedRectangle(cornerRadius: PanelToken.Radius.preview)
        )
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Radius.preview)
                .strokeBorder(PanelToken.hairline, lineWidth: 1)
        )
    }

    private var hsv: ColorFormat.HSV {
        var current = ColorFormat.hsv(targetColor)
        current.hue = ColorFormat.resolvedHue(for: targetColor, pending: pendingHue)
        return current
    }

    // MARK: - 色相 / 饱和度-明度

    private var svArea: some View {
        GeometryReader { geo in
            let current = hsv
            Circle()
                .fill(Color(targetColor))
                .frame(width: PanelToken.Size.svThumb, height: PanelToken.Size.svThumb)
                .overlay(Circle().strokeBorder(
                    .white, lineWidth: PanelToken.Component.mainPanel.picker.thumbWhiteRingWidth
                ))
                .overlay(
                    Circle()
                        .strokeBorder(
                            Color.black.opacity(0.35),
                            lineWidth: PanelToken.Component.mainPanel.picker.thumbRingWidth
                        )
                        .padding(-PanelToken.Component.mainPanel.picker.thumbRingWidth)
                )
                .tokenShadow(PanelToken.Shadow.thumbSV)
                .position(
                    x: current.sat * geo.size.width,
                    y: (1 - current.val) * geo.size.height
                )
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let width = max(geo.size.width, 1)
                            let height = max(geo.size.height, 1)
                            var next = hsv
                            next.sat = min(max(value.location.x / width, 0), 1)
                            next.val = 1 - min(max(value.location.y / height, 0), 1)
                            pendingHue = next.hue
                            onSetColor(ColorFormat.rgb(next))
                        }
                )
        }
        .frame(height: PanelToken.Size.svHeight)
        .frame(maxWidth: .infinity)
        .background(svGradient)
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Radius.field)
                .strokeBorder(PanelToken.swatchHairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: PanelToken.Radius.field))
    }

    /// 原型：`to top,#000,transparent` 叠 `to right,#fff,hsl(h,100%,50%)`。
    private var svGradient: some View {
        let hueColor = Color(ColorFormat.HSV(hue: hsv.hue, sat: 1, val: 1))
        return ZStack {
            LinearGradient(
                colors: [.white, hueColor],
                startPoint: .leading,
                endPoint: .trailing
            )
            LinearGradient(
                colors: [.black, .clear],
                startPoint: .bottom,
                endPoint: .top
            )
        }
    }

    private var hueArea: some View {
        GeometryReader { geo in
            let current = hsv
            // 滑块外半径（16 圆 + 1pt 外环）：两端夹在轨道内，不出滑条范围。
            let r = PanelToken.Size.hueThumb / 2
                + PanelToken.Component.mainPanel.picker.thumbRingWidth
            let span = max(geo.size.width - 2 * r, 1)
            Circle()
                .fill(Color(ColorFormat.HSV(hue: current.hue, sat: 1, val: 1)))
                .frame(width: PanelToken.Size.hueThumb, height: PanelToken.Size.hueThumb)
                .overlay(Circle().strokeBorder(
                    .white, lineWidth: PanelToken.Component.mainPanel.picker.thumbWhiteRingWidth
                ))
                .overlay(
                    Circle()
                        .strokeBorder(
                            Color.black.opacity(0.3),
                            lineWidth: PanelToken.Component.mainPanel.picker.thumbRingWidth
                        )
                        .padding(-PanelToken.Component.mainPanel.picker.thumbRingWidth)
                )
                .tokenShadow(PanelToken.Shadow.thumbHue)
                .position(
                    x: r + (current.hue / 360) * span,
                    y: geo.size.height / 2
                )
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let x = min(max(value.location.x, r), r + span)
                            var next = hsv
                            // 原型封顶 359.99，避免拖到最右跳回纯红；映射同滑块内夹范围。
                            next.hue = min(max(((x - r) / span) * 360, 0), 359.99)
                            pendingHue = next.hue
                            onSetColor(ColorFormat.rgb(next))
                        }
                )
        }
        .frame(height: PanelToken.Size.hueHeight)
        .frame(maxWidth: .infinity)
        // 只裁渐变底色，不裁整块：滑块到两端时溢出轨道不被切（原型同）。
        .background(hueGradient.clipShape(RoundedRectangle(cornerRadius: PanelToken.Radius.hue)))
        .overlay(
            RoundedRectangle(cornerRadius: PanelToken.Radius.hue)
                .strokeBorder(PanelToken.swatchHairline, lineWidth: 1)
        )
    }

    private var hueGradient: some View {
        LinearGradient(
            stops: [
                .init(color: Color(red: 1, green: 0, blue: 0), location: 0),
                .init(color: Color(red: 1, green: 1, blue: 0), location: 0.17),
                .init(color: Color(red: 0, green: 1, blue: 0), location: 0.33),
                .init(color: Color(red: 0, green: 1, blue: 1), location: 0.5),
                .init(color: Color(red: 0, green: 0, blue: 1), location: 0.67),
                .init(color: Color(red: 1, green: 0, blue: 1), location: 0.83),
                .init(color: Color(red: 1, green: 0, blue: 0), location: 1)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    // MARK: - 12 常用色

    private var presetGrid: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: PanelToken.Size.presetGap),
            count: 12
        )
        return LazyVGrid(columns: columns, spacing: PanelToken.Size.presetGap) {
            ForEach(PanelToken.presets, id: \.self) { preset in
                PresetCell(
                    color: preset,
                    onPick: {
                        pendingHue = nil
                        onSetColor(preset)
                    },
                    onHover: { hoverPreset = $0 ? preset : nil }
                )
            }
        }
    }
}

/// 常用色格：点击写入当前目标槽，hover 放大 1.12 并联动预览。
private struct PresetCell: View {
    let color: ColorFormat.RGB
    let onPick: () -> Void
    let onHover: (Bool) -> Void

    @State private var hovering = false

    var body: some View {
        Button {
            onPick()
        } label: {
            Color(color)
                .aspectRatio(1, contentMode: .fit)
                .overlay(
                    RoundedRectangle(cornerRadius: PanelToken.Radius.preset)
                        .strokeBorder(PanelToken.swatchHairline, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: PanelToken.Radius.preset))
                .scaleEffect(hovering ? 1.12 : 1)
        }
        .buttonStyle(.plain)
        // 审计 D2：常用色格给出具体颜色名（原只有裸色块无名称）。
        .accessibilityLabel(L10n.trf("常用色 %@", ColorFormat.hexString(color)))
        .onHover {
            hovering = $0
            onHover($0)
        }
    }
}
