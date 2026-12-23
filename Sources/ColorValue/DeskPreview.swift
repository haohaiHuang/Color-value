import SwiftUI

enum DeskTemplate: String, CaseIterable {
    case music, tasks, chat, product, components, journal, poster, dashboard

    var exportSize: CGSize {
        switch self {
        case .journal: CGSize(width: 640, height: 400)
        case .poster: CGSize(width: 640, height: 800)
        case .dashboard: CGSize(width: 640, height: 480)
        default: CGSize(width: 640, height: 722)
        }
    }

    // The dashboard has a flexible chart area; the other layouts fit their own artboards.
    fileprivate var layoutSize: CGSize? {
        switch self {
        case .journal: CGSize(width: 576, height: 360)
        case .poster: CGSize(width: 400, height: 500)
        case .dashboard: nil
        default: CGSize(width: 418, height: 472)
        }
    }

    func usage(_ role: PaletteEngine.RoleKey) -> String {
        switch (self, role) {
        case (_, .bg): studioText("页面底色", "Page background")
        case (.music, .primary): studioText("播放按钮和已播放进度", "Play button and elapsed track")
        case (.music, .surface): studioText("未播放的进度条", "Remaining track")
        case (.music, .accent): studioText("收藏爱心", "Favorite heart")
        case (.music, .text): studioText("歌名、时间和切歌图标", "Track title, time and skip icons")
        case (.music, .onPrimary): studioText("播放三角图标", "Play triangle")
        case (.tasks, .primary): studioText("新建按钮、已完成标记和进度", "New task, completed items and progress")
        case (.tasks, .accent): studioText("待办标记和未完成进度", "Open items and remaining progress")
        case (.tasks, .surface): studioText("任务状态标签底色", "Task status labels")
        case (.chat, .primary): studioText("助手标识和发送图标", "Assistant and send icons")
        case (.chat, .accent): studioText("操作图标和输入框边线", "Message actions and input outline")
        case (.chat, .surface): studioText("消息气泡底色", "Message bubble")
        case (.product, .primary): studioText("购物袋图标和购买按钮", "Shopping bag and purchase button")
        case (.product, .accent): studioText("商品说明", "Product details")
        case (.product, .surface): studioText("商品图片底色", "Product image background")
        case (.components, .primary): studioText("勾选标记和保存按钮", "Checkbox and save button")
        case (.components, .accent): studioText("输入框边线", "Input outline")
        case (.components, .surface): studioText("提示条底色", "Notification background")
        case (.journal, .primary): studioText("山景和阅读按钮", "Mountains and reading button")
        case (.journal, .surface): studioText("手记底色和太阳", "Article background and sun")
        case (.journal, .text2): studioText("正文和刊号", "Article and issue number")
        case (.poster, .primary): studioText("山景", "Mountains")
        case (.poster, .surface): studioText("太阳", "Sun")
        case (.poster, .onPrimary): studioText("海报标题和刊号", "Poster title and issue number")
        case (.dashboard, .surface): studioText("图表卡片底色", "Chart card background")
        case (.dashboard, .primary): studioText("柱形图", "Chart columns")
        case (.dashboard, .accent): studioText("最高的一根柱子", "Highest column")
        case (.dashboard, .success): studioText("增长百分比", "Growth percentage")
        case (.dashboard, .text2): studioText("图表标题", "Chart title")
        case (.tasks, .onPrimary), (.components, .onPrimary), (.product, .onPrimary), (.journal, .onPrimary):
            studioText("按钮上的文字", "Button label")
        case (_, .text) where self != .poster: studioText("标题和正文", "Titles and body text")
        default: studioText("当前模板未使用此色", "Unused in this template")
        }
    }

    var name: String {
        switch self {
        case .music: studioText("音乐播放器", "Music player")
        case .tasks: studioText("项目管理", "Project tasks")
        case .chat: studioText("AI 对话", "AI chat")
        case .product: studioText("商品详情", "Product page")
        case .journal: studioText("旅行手记", "Journal")
        case .poster: studioText("海报", "Poster")
        case .dashboard: studioText("数据看板", "Dashboard")
        case .components: studioText("组件样式", "Components")
        }
    }
}

/// Every visible control in a mock product selects a color; it does not run the product.
struct DeskPreview: View {
    let template: DeskTemplate
    let palette: DeskPalette
    let edit: (Int) -> Void
    private static let artwork = NSImage(contentsOf: DeskAsset.url("Vinyl"))
    private var paper: Color { Color(palette[0]) }
    private var surface: Color { Color(palette[1]) }
    private var primary: Color { Color(palette[2]) }
    private var secondary: Color { Color(palette[3]) }
    private var text: Color { Color(palette[4]) }
    private var onPrimary: Color { Color(palette.scheme.onPrimary) }
    private var onSurface: Color { DeskPalette.ink(palette[1]) }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                paper.contentShape(Rectangle()).onTapGesture { edit(0) }
                if let layout = template.layoutSize {
                    preview
                        .frame(width: layout.width, height: layout.height)
                        .scaleEffect(min(geo.size.width / layout.width, geo.size.height / layout.height))
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                } else {
                    preview
                }
            }
            .foregroundStyle(text).buttonStyle(.plain)
        }.clipped()
    }

    @ViewBuilder private var preview: some View {
        switch template {
        case .music: player
        case .tasks: tasks
        case .chat: chat
        case .product: product
        case .components: components
        case .journal: StudioSceneView(scheme: palette.scheme, scene: .journal, edit: edit)
        case .poster: StudioSceneView(scheme: palette.scheme, scene: .poster, edit: edit)
        case .dashboard: StudioSceneView(scheme: palette.scheme, scene: .dashboard, edit: edit)
        }
    }

    private func target<Content: View>(_ index: Int, @ViewBuilder _ content: () -> Content) -> some View {
        Button { edit(index) } label: { content().contentShape(Rectangle()) }
            .help(studioText("修改", "Edit ") + DeskPalette.role(index))
            .accessibilityLabel(studioText("修改", "Edit ") + DeskPalette.role(index))
    }

    private func artwork(width: CGFloat) -> some View {
        Group {
            if let image = Self.artwork {
                Image(nsImage: image).resizable().scaledToFit()
                    .shadow(color: .black.opacity(0.13), radius: 5, y: 4)
            }
        }.frame(width: width)
    }

    private var player: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "chevron.down")
                Spacer()
                Text(studioText("正在播放", "Now Playing")).font(.system(size: 15, weight: .medium))
                Spacer()
                Image(systemName: "ellipsis")
            }
            .font(.system(size: 17))
            .frame(height: 24).padding(.horizontal, 28)
            .contentShape(Rectangle()).onTapGesture { edit(4) }
            Spacer().frame(height: 18)
            artwork(width: 276).frame(height: 215)
            Spacer().frame(height: 14)
            VStack(spacing: 0) {
                HStack {
                    target(4) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(studioText("午后四时", "Four in the Afternoon")).font(.system(size: 24, weight: .semibold))
                            Text(studioText("季川", "Ji Chuan")).font(.system(size: 16)).opacity(0.78)
                        }
                    }
                    Spacer()
                    target(3) { Image(systemName: "heart").font(.system(size: 22, weight: .light)).foregroundStyle(secondary) }
                }
                Spacer().frame(height: 17)
                HStack(spacing: 12) {
                    target(4) { Text("01:46") }
                    target(2) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(surface).frame(height: 4)
                                Capsule().fill(primary).frame(width: geo.size.width * 106 / 272, height: 4)
                                Circle().fill(primary).frame(width: 12, height: 12)
                                    .offset(x: geo.size.width * 106 / 272 - 6)
                            }.frame(height: 22)
                        }.frame(height: 22)
                    }
                    target(4) { Text("04:32") }
                }.font(.system(size: 13).monospacedDigit())
                Spacer().frame(height: 16)
                HStack(spacing: 47) {
                    target(4) { Image(systemName: "backward.end.fill") }
                    target(2) {
                        Image(systemName: "play.fill").font(.system(size: 22))
                            .foregroundStyle(onPrimary)
                            .offset(x: 2).frame(width: 57, height: 57).background(primary, in: Circle())
                    }
                    target(4) { Image(systemName: "forward.end.fill") }
                }.font(.system(size: 21))
            }.padding(.horizontal, 40)
        }.frame(height: 472)
    }

    private func title(_ title: String, icon: String) -> some View {
        HStack {
            target(4) { Text(title).font(.system(size: 24, weight: .semibold)) }
            Spacer()
            target(2) { Image(systemName: icon).font(.system(size: 17)).foregroundStyle(primary) }
        }
    }

    private func action(_ label: String) -> some View {
        target(2) {
            Text(label).font(.system(size: 15, weight: .medium))
                .frame(maxWidth: .infinity).frame(height: 42)
                .foregroundStyle(onPrimary).background(primary, in: RoundedRectangle(cornerRadius: 7))
        }
    }

    private var tasks: some View {
        VStack(alignment: .leading, spacing: 0) {
            title(studioText("本周任务", "This week"), icon: "line.3.horizontal.decrease")
            Spacer()
            target(3) {
                HStack(spacing: 10) {
                    Capsule().fill(secondary).frame(height: 5).overlay(alignment: .leading) {
                        Capsule().fill(primary).frame(width: 120)
                    }
                    Text("2 / 5").monospacedDigit()
                }
            }
            Spacer()
            ForEach(Array([studioText("整理设计文件", "Organize design files"), studioText("校对登录文案", "Review sign-in copy"),
                           studioText("更新图标规范", "Update icon guidelines"), studioText("制作交互原型", "Create prototype"),
                           studioText("发布版本说明", "Publish release notes")].enumerated()), id: \.offset) { i, label in
                HStack(spacing: 12) {
                    target(i < 2 ? 2 : 3) {
                        Image(systemName: i < 2 ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(i < 2 ? primary : secondary).font(.system(size: 19))
                    }
                    target(4) { Text(label).strikethrough(i < 2).opacity(i < 2 ? 0.7 : 1) }
                    Spacer()
                    target(1) {
                        Text(i < 2 ? studioText("已完成", "Done") : studioText("待办", "To do"))
                            .font(.system(size: 12)).padding(.horizontal, 9).padding(.vertical, 4)
                            .foregroundStyle(onSurface).background(surface, in: RoundedRectangle(cornerRadius: 4))
                    }
                }.frame(height: 52)
                Rectangle().fill(text.opacity(0.12)).frame(height: 1)
            }
            Spacer()
            action(studioText("＋ 新建任务", "＋ New task"))
        }.font(.system(size: 15)).padding(30)
    }

    private var chat: some View {
        VStack(alignment: .leading, spacing: 22) {
            title(studioText("新对话", "New chat"), icon: "square.and.pencil")
            HStack {
                Spacer()
                target(1) {
                    Text(studioText("怎么给阅读应用搭配颜色？", "What colors suit a reading app?"))
                        .padding(14).foregroundStyle(onSurface).background(surface, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            target(2) { Label(studioText("设计助手", "Design assistant"), systemImage: "circle.hexagongrid.fill").foregroundStyle(primary) }
            target(4) {
                Text(studioText("先选一个舒服的纸张底色，再选清晰的正文色。把最醒目的颜色留给书签和阅读进度。", "Start with a comfortable paper tone and legible text. Reserve the strongest accent for bookmarks and reading progress."))
                    .lineSpacing(6).multilineTextAlignment(.leading)
            }
            target(3) {
                HStack(spacing: 18) {
                    Image(systemName: "doc.on.doc")
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Image(systemName: "hand.thumbsup")
                }.foregroundStyle(secondary)
            }
            Spacer()
            HStack {
                target(4) { Image(systemName: "plus") }
                target(4) { Text(studioText("输入消息", "Message")).opacity(0.75) }
                Spacer()
                target(2) { Image(systemName: "arrow.up.circle.fill").font(.system(size: 29)).foregroundStyle(primary) }
            }.padding(12).overlay(RoundedRectangle(cornerRadius: 12).stroke(secondary).allowsHitTesting(false))
        }.font(.system(size: 16)).padding(30)
    }

    private var product: some View {
        VStack(alignment: .leading, spacing: 12) {
            title(studioText("唱片店", "Record shop"), icon: "bag")
            target(1) {
                artwork(width: 223).frame(maxWidth: .infinity).frame(height: 218).background(surface)
            }
            HStack {
                target(4) { Text(studioText("午后四时", "Four in the Afternoon")).font(.system(size: 22, weight: .semibold)) }
                Spacer()
                target(4) { Text("¥ 168").font(.system(size: 19, weight: .medium)) }
            }
            target(3) { Text(studioText("季川   /   12 英寸黑胶", "Ji Chuan   /   12-inch vinyl")).foregroundStyle(secondary) }
            Spacer()
            action(studioText("加入购物袋", "Add to bag"))
        }.padding(30)
    }

    private var components: some View {
        VStack(alignment: .leading, spacing: 22) {
            title(studioText("组件样式", "Components"), icon: "square.grid.2x2")
            target(4) { Text(studioText("电子邮箱", "Email address")) }
            target(3) {
                Text("studio@example.com").frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12).overlay(RoundedRectangle(cornerRadius: 6).stroke(secondary, lineWidth: 2))
            }
            target(2) { Label(studioText("接收更新", "Receive updates"), systemImage: "checkmark.square.fill").foregroundStyle(primary) }
            target(1) {
                Label(studioText("更改将自动保存", "Changes save automatically"), systemImage: "info.circle")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .foregroundStyle(onSurface).background(surface, in: RoundedRectangle(cornerRadius: 6))
            }
            Spacer()
            action(studioText("保存设置", "Save settings"))
        }.font(.system(size: 16)).padding(30)
    }
}

struct StudioSceneView: View {
    let scheme: PaletteEngine.Scheme
    enum Scene { case journal, poster, dashboard }
    let scene: Scene
    let edit: (Int) -> Void

    var body: some View {
        Group {
            switch scene {
            case .journal: journal
            case .poster: poster
            case .dashboard: dashboard
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Color(scheme.text)).background(Color(scheme.bg).onTapGesture { edit(0) }).clipped()
    }

    private var journal: some View {
        HStack(spacing: 0) {
            RidgePrint(scheme: scheme)
                .frame(width: 256)
                .onTapGesture { edit(2) }
            VStack(alignment: .leading, spacing: 16) {
                Text("FIELD NOTES   /   07")
                    .tracking(1.4).font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color(scheme.text2)).onTapGesture { edit(7) }
                Text(studioText("群山来信", "Alpine letters"))
                    .font(.system(size: 32, weight: .semibold, design: .serif))
                    .lineLimit(1).minimumScaleFactor(0.8).onTapGesture { edit(4) }
                Text(studioText("清晨六点，沿山脊向北。\n云散开时，湖面刚好亮起来。", "A northbound walk at dawn.\nThe lake lights up as the mist lifts."))
                    .font(.system(size: 17)).lineSpacing(6).foregroundStyle(Color(scheme.text2))
                    .fixedSize(horizontal: false, vertical: true).onTapGesture { edit(7) }
                HStack(spacing: 12) {
                    Text(studioText("阅读手记", "Read story"))
                    Image(systemName: "arrow.up.right")
                }.font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 15).padding(.vertical, 10)
                    .foregroundStyle(Color(scheme.onPrimary)).background(Color(scheme.primary), in: Capsule())
                    .onTapGesture { edit(2) }.padding(.top, 8)
            }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(Color(scheme.surface).onTapGesture { edit(1) })
        }.clipShape(RoundedRectangle(cornerRadius: 10)).padding(18)
    }

    private var poster: some View {
        ZStack(alignment: .bottomLeading) {
            RidgePrint(scheme: scheme).onTapGesture { edit(2) }
            VStack(alignment: .leading, spacing: 6) {
                Text("RIDGELINE").font(.system(size: 52, weight: .heavy, design: .rounded))
                    .tracking(-2).lineLimit(1).minimumScaleFactor(0.7)
                Text("VOL. 07  /  46° 31′ N").font(.system(size: 12, weight: .medium, design: .monospaced))
                    .tracking(1.2)
            }.foregroundStyle(Color(scheme.onPrimary)).onTapGesture { edit(8) }.padding(22)
        }.padding(12)
    }

    private var dashboard: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 418, geo.size.height / 400)
            VStack(alignment: .leading, spacing: 14 * scale) {
                Text(studioText("本周徒步距离", "Distance this week"))
                    .font(.system(size: 16 * scale, weight: .medium))
                    .foregroundStyle(Color(scheme.text2)).onTapGesture { edit(7) }
                HStack(alignment: .lastTextBaseline) {
                    Text("42.6 km").font(.system(size: 40 * scale, weight: .semibold, design: .rounded))
                        .onTapGesture { edit(4) }
                    Spacer()
                    Text("↗ 12.4%").font(.system(size: 16 * scale, weight: .semibold))
                        .foregroundStyle(Color(scheme.success)).onTapGesture { edit(9) }
                }
                dashboardChart(scale: scale)
            }.padding(22 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 12 * scale).fill(Color(scheme.surface)).onTapGesture { edit(1) })
                .padding(16 * scale)
        }
    }

    private func dashboardChart(scale: CGFloat) -> some View {
        let days = [studioText("一", "Mon"), studioText("二", "Tue"), studioText("三", "Wed"),
                    studioText("四", "Thu"), studioText("五", "Fri"), studioText("六", "Sat"), studioText("日", "Sun")]
        return VStack(spacing: 9 * scale) {
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    VStack(spacing: 0) {
                        ForEach(0..<4) { line in
                            if line > 0 { Spacer(minLength: 0) }
                            Rectangle().fill(Color(scheme.text2).opacity(0.16)).frame(height: 1)
                        }
                    }.allowsHitTesting(false)
                    HStack(alignment: .bottom, spacing: 12 * scale) {
                        ForEach([36, 72, 45, 53, 86, 60, 95], id: \.self) { height in
                            RoundedRectangle(cornerRadius: 5 * scale)
                                .fill(Color(height == 95 ? scheme.accent : scheme.primary))
                                .frame(height: geo.size.height * CGFloat(height) / 100)
                                .onTapGesture { edit(height == 95 ? 3 : 2) }
                        }
                    }
                }
            }
            HStack(spacing: 12 * scale) {
                ForEach(days, id: \.self) { day in
                    Text(day).font(.system(size: 12 * scale, weight: .medium))
                        .foregroundStyle(Color(scheme.text2)).frame(maxWidth: .infinity)
                }
            }.onTapGesture { edit(7) }
        }
    }
}

/// A small screen print drawn entirely from the active theme, also used by PNG export.
private struct RidgePrint: View {
    let scheme: PaletteEngine.Scheme

    var body: some View {
        Canvas { context, size in
            // Keep the mountain slopes, trees and sun in the same illustration coordinates.
            let w: CGFloat = 400, h: CGFloat = 500
            let scale = max(size.width / w, size.height / h)
            var context = context
            context.translateBy(x: (size.width - w * scale) / 2, y: (size.height - h * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            func tone(_ a: ColorFormat.RGB, _ b: ColorFormat.RGB, _ t: Double) -> Color {
                Color(PaletteEngine.mix(a, b, t))
            }
            context.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(tone(scheme.bg, scheme.primary, 0.17)))
            let sun = min(w, h) * 0.29
            context.fill(Path(ellipseIn: CGRect(x: w * 0.62 - sun / 2, y: h * 0.28 - sun / 2, width: sun, height: sun)),
                         with: .color(Color(scheme.surface)))
            let ridges: [[Double]] = [
                [0.46, 0.39, 0.42, 0.32, 0.35, 0.26, 0.31, 0.36, 0.43, 0.39, 0.44, 0.35, 0.45],
                [0.33, 0.38, 0.43, 0.45, 0.52, 0.49, 0.46, 0.51, 0.55, 0.47, 0.42, 0.36, 0.34],
                [0.54, 0.57, 0.53, 0.56, 0.61, 0.64, 0.68, 0.58, 0.54, 0.50, 0.47, 0.50, 0.47],
                [0.58, 0.61, 0.66, 0.68, 0.72, 0.74, 0.77, 0.75, 0.72, 0.67, 0.64, 0.61, 0.55]
            ]
            for (level, heights) in ridges.enumerated() {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for i in 0...240 {
                    let f = Double(i) / 20
                    let k = min(Int(f), heights.count - 2)
                    let y = heights[k] + (heights[k + 1] - heights[k]) * (f - Double(k))
                    let grain = sin(Double(i) * 0.61 + Double(level)) * 0.006 + sin(Double(i) * 2.37) * 0.004
                    path.addLine(to: CGPoint(x: Double(i) * w / 240, y: (y + grain) * h))
                }
                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                context.fill(path, with: .color(tone(scheme.bg, scheme.primary, [0.36, 0.52, 0.76, 1.0][level])))
            }
            for i in 0..<62 {
                let x = w * Double(i) / 60
                let base = h * (0.84 - 0.23 * abs(2 * x / w - 1))
                let height = h * (0.04 + 0.14 * abs(sin(Double(i) * 27.3))) * (0.45 + abs(x / w - 0.5))
                var tree = Path()
                tree.move(to: CGPoint(x: x, y: base - height))
                tree.addLine(to: CGPoint(x: x - height * 0.19, y: base))
                tree.addLine(to: CGPoint(x: x + height * 0.19, y: base))
                tree.closeSubpath()
                context.fill(tree, with: .color(Color(scheme.primary)))
            }
        }.clipped()
    }
}
