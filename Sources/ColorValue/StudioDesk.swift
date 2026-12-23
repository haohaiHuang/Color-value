import SwiftUI
import UniformTypeIdentifiers

struct StudioPagePicker: View {
    @ObservedObject var studio: StudioSession

    var body: some View {
        Picker("", selection: Binding(get: { studio.page }, set: studio.navigate)) {
            ForEach(StudioPage.tabs, id: \.self) { page in Text(page.name).tag(page) }
        }.labelsHidden().pickerStyle(.segmented).fixedSize()
    }
}

struct StudioDesk: View {
    @ObservedObject var studio: StudioSession
    @ObservedObject var desk: DeskSession
    @ObservedObject var source: StudioImage
    @ObservedObject var model: PanelModel
    @State private var showImporter = false
    @State private var targeted = false
    @State private var sidebar = true
    @State private var inspector = true
    @State private var samplingPoint: CGPoint?
    private var busy: Bool { source.loading || desk.analyzing }
    private var role: String { DeskPalette.role(desk.selected) }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 660 || geometry.size.width < 1020
            let inset: CGFloat = compact ? 14 : StudioStyle.inset
            let left = max(198, min(274, geometry.size.width * 0.215))
            let right = max(238, min(306, geometry.size.width * 0.244))
            HStack(spacing: 0) {
                if sidebar {
                    VStack(alignment: .leading, spacing: compact ? 12 : 20) {
                        sources(compact: compact)
                        StudioSidebar(studio: studio, desk: desk, model: model, shelf: studio.shelf,
                                      cards: studio.cards, compact: compact)
                    }
                    .padding(inset).frame(width: left).frame(maxHeight: .infinity, alignment: .top)
                    .background(StudioStyle.surface)
                }
                StudioPalette(studio: studio, desk: desk, model: model)
                    .padding(inset).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(StudioStyle.canvas)
                if inspector {
                    StudioEditor(desk: desk, model: model, page: studio.page, onSave: studio.shelf.remember)
                        .padding(inset).frame(width: right).frame(maxHeight: .infinity, alignment: .topLeading)
                        .background(StudioStyle.surface)
                }
            }
        }
        .font(StudioStyle.body)
        .frame(minWidth: 860, minHeight: 576)
        .background(StudioStyle.surface)
        .toolbarBackground(StudioStyle.surface, for: .windowToolbar)
        .overlay { if targeted { Rectangle().strokeBorder(Color.accentColor, lineWidth: 3).allowsHitTesting(false) } }
        .toolbar { controls }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result { source.load(url) }
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $targeted, perform: receive)
        .onPasteCommand(of: [.fileURL, .image]) { _ = receive($0) }
        .onAppear {
            if source.document == nil && desk.board == nil && !source.loading { desk.openSample() }
        }
        .task(id: source.document?.id) {
            if let document = source.document { await desk.accept(document) }
        }
        .onChange(of: source.loadFailed) { _, failed in
            if failed { desk.message = studioText("图片无法打开。请使用不超过 6400 万像素的图片。", "Cannot open this image. Try an image up to 64 megapixels.") }
        }
        .onReceive(studio.cards.$editingColor) { color in
            if color != nil { sidebar = true; inspector = true }
        }
        .onChange(of: desk.board?.palette.scheme) { previous, current in
            guard studio.checkingPalette, let current,
                  previous == nil || (model.front == previous?.text && model.back == previous?.bg) else { return }
            if model.front != current.text { model.setSlot(.front, current.text) }
            if model.back != current.bg { model.setSlot(.back, current.bg) }
        }
        .alert(studioText("拾色 Studio", "ColorValue Studio"), isPresented: Binding(
            get: { desk.message != nil }, set: { if !$0 { desk.message = nil } }
        )) { Button(studioText("好", "OK")) { desk.message = nil } } message: { Text(desk.message ?? "") }
    }

    @ToolbarContentBuilder private var controls: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { sidebar.toggle() } label: {
                Label(studioText("色库", "Library"), systemImage: "sidebar.left")
            }
            Button { desk.undo() } label: {
                Label(studioText("撤销配色修改", "Undo palette edit"), systemImage: "arrow.uturn.backward")
            }.keyboardShortcut("z", modifiers: .command).disabled(!desk.canUndo || busy)
        }
        ToolbarItem(placement: .principal) {
            Button(studioText("返回工作台", "Back to Studio")) { studio.navigate(studio.returnPage) }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if let board = desk.board {
                exportMenu(board).disabled(busy)
            }
            Button { inspector.toggle() } label: {
                Label(studioText("调色", "Adjust"), systemImage: "sidebar.right")
            }
        }
    }

    private func sources(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : StudioStyle.gap) {
            HStack(spacing: 4) {
                Text(studioText("取色", "Colors")).font(StudioStyle.heading)
                Spacer()
                Button { pickScreen() } label: {
                    Image(systemName: "eyedropper").studioIcon(studioText("从屏幕取色替换", "Pick screen color for ") + role)
                }.buttonStyle(.plain).disabled(model.sampling || busy || desk.board == nil)
                Button(studioText("换图", "Open")) { showImporter = true }
                    .buttonStyle(StudioButtonStyle()).keyboardShortcut("o", modifiers: .command)
            }
            Text(studioText("点图或色块替换「\(role)」", "Click to replace \(role)"))
                .font(StudioStyle.label).foregroundStyle(StudioStyle.muted)
                .lineLimit(1).minimumScaleFactor(0.92)
            photo.frame(height: compact ? 118 : 168).clipShape(RoundedRectangle(cornerRadius: StudioStyle.radius))
            if let board = desk.board {
                HStack(spacing: 8) {
                    HStack(spacing: 0) {
                        ForEach(DeskPalette.keys.indices, id: \.self) { i in
                            let color = board.samples[i]
                            Button { studio.select(color) } label: {
                                Color(color).frame(height: 32).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            .help(studioText("替换", "Replace ") + role + " · " + ColorFormat.hexString(color))
                            .accessibilityLabel(ColorFormat.hexString(color))
                        }
                    }.clipShape(RoundedRectangle(cornerRadius: 6))
                    Button { Task { await desk.refresh() } } label: {
                        Image(systemName: "arrow.triangle.2.circlepath").studioIcon(studioText("从照片重新取色", "Resample photo"))
                    }.buttonStyle(.plain).disabled(busy)
                }
            }
            HStack(spacing: 6) {
                Button { desk.useImage() } label: {
                    Text(studioText("应用整套配色", "Apply palette")).frame(maxWidth: .infinity)
                }.buttonStyle(StudioButtonStyle()).disabled(busy || desk.board == nil)
                Menu {
                    Button(studioText("围绕「\(role)」重新配色", "Generate from \(role)")) { desk.generate() }
                    Menu(studioText("预设配色", "Presets")) {
                        ForEach(PaletteEngine.Style.all) { style in
                            Button(L10n.tr(style.name)) { desk.generate(style: style) }
                        }
                    }
                    Divider()
                    Button(studioText("粘贴图片", "Paste image")) {
                        if let image = NSImage(pasteboard: .general) { source.load(image) }
                        else { desk.message = studioText("剪贴板中没有图片。", "No image on the clipboard.") }
                    }
                    Button(studioText("恢复示例图片", "Restore example")) { desk.openSample() }
                    Divider()
                    Button(studioText("冻结屏幕与框选", "Freeze and Select")) { studio.freeze() }
                    Button(studioText("取色并固定", "Pick and Pin")) { studio.sample(pin: true) }
                    Button(studioText("连续取色 · Esc 结束", "Collect · Esc to finish")) { studio.sample(collect: true) }
                    Button(studioText("拾色", "ColorValue")) { ColorValueApp.showPicker() }
                } label: {
                    Image(systemName: "ellipsis").studioIcon(studioText("更多取色和配色方式", "More color options"))
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
        }
    }

    private var photo: some View {
        GeometryReader { geo in
            ZStack {
                StudioStyle.raised
                if let board = desk.board {
                    let raster = board.document.raster
                    let scale = min(geo.size.width / CGFloat(raster.width), geo.size.height / CGFloat(raster.height))
                    let size = CGSize(width: CGFloat(raster.width) * scale, height: CGFloat(raster.height) * scale)
                    Image(decorative: raster.image, scale: 1).resizable().interpolation(.high)
                        .frame(width: size.width, height: size.height)
                        .overlay(alignment: .topLeading) {
                            if let point = samplingPoint, let color = desk.current {
                                Circle().fill(Color(color)).overlay(Circle().strokeBorder(.white, lineWidth: 2))
                                    .shadow(radius: 2).frame(width: 19, height: 19)
                                    .position(x: point.x * size.width, y: point.y * size.height)
                                    .allowsHitTesting(false)
                            }
                        }
                        .contentShape(Rectangle()).gesture(sample(size)).disabled(busy)
                        .accessibilityLabel(studioText("从图片取色替换", "Sample image for ") + role)
                }
                if busy { ProgressView().controlSize(.small) }
            }
        }
    }

    private func sample(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { value in
            let point = CGPoint(x: max(0, min(1, value.location.x / size.width)),
                                y: max(0, min(1, value.location.y / size.height)))
            samplingPoint = point
            desk.sample(point, index: desk.selected)
        }.onEnded { _ in
            desk.finishDrag()
            if let color = desk.current { studio.shelf.remember(color) }
            samplingPoint = nil
        }
    }

    private func pickScreen() {
        let index = desk.selected
        SystemSample.start(model, mode: .pick) { color in
            desk.change(DeskPick(color: color), at: index)
            studio.shelf.remember(color)
            model.copy("studio-hex", ColorFormat.hexString(color))
        }
    }

    private func receive(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers where source.load(provider) { return true }
        return false
    }

    private func exportMenu(_ board: DeskSession.Board) -> some View {
        Menu {
            Button(studioText("复制五色 HEX", "Copy five HEX values")) { model.copy("palette-export", board.palette.hex) }
            Button(studioText("复制五色 CSS", "Copy five CSS variables")) { model.copy("palette-export", board.palette.css) }
            Divider()
            ForEach(StudioExport.allCases, id: \.self) { format in
                Button(format == .css ? studioText("复制完整 CSS（明暗两套）", "Copy CSS (light and dark)")
                       : studioText("复制 ", "Copy ") + format.rawValue) {
                    model.copy("palette-export", format.text(board.output()))
                }
            }
            Divider()
            Button(studioText("保存模板预览和五色…", "Save preview and colors…")) { export(board.palette, full: false) }
            Button(studioText("保存模板预览和完整色板…", "Save preview and all swatches…")) { export(board.palette, full: true) }
            Button(studioText("存到我的色板", "Save to palettes")) { studio.shelf.save(board.saved(desk.name)) }
        } label: {
            Label(model.copiedKey == "palette-export" ? studioText("已复制", "Copied") : studioText("导出", "Export"),
                  systemImage: "square.and.arrow.up")
        }.menuStyle(.button).labelStyle(.titleAndIcon).fixedSize()
    }

    private func export(_ palette: DeskPalette, full: Bool) {
        let panel = NSSavePanel()
        panel.title = studioText("保存配色预览", "Save Palette Preview")
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = desk.name + ".png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.standardizedFileURL != desk.board?.document.sourceURL?.standardizedFileURL else {
            desk.message = studioText("请换一个文件名，保留原图。", "Choose a different name to preserve the original.")
            return
        }
        let size = desk.template.exportSize
        let content = VStack(spacing: 0) {
            DeskPreview(template: desk.template, palette: palette) { _ in }.frame(width: size.width, height: size.height)
            let rows = full ? PaletteEngine.roleRows : [Array(DeskPalette.roles.prefix(5))]
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(row, id: \.self) { role in
                        let color = palette.scheme[role]
                        VStack(spacing: 5) {
                            Text(L10n.role(PaletteEngine.roleMeta[role]?.name ?? role.rawValue))
                            Text(ColorFormat.hexString(color)).monospacedDigit()
                        }.font(.system(size: 14)).foregroundStyle(DeskPalette.ink(color))
                            .frame(maxWidth: .infinity).frame(height: 80).background(Color(color))
                    }
                }
            }
        }.frame(width: size.width)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let output = renderer.cgImage else { desk.message = studioText("无法生成图片", "Unable to render preview"); return }
        Task {
            do { try await StudioImageDocument.savePNG(output, to: url) }
            catch { desk.message = L10n.tr(error.localizedDescription) }
        }
    }
}
