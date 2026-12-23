import SwiftUI

struct ContentView: View {
    @ObservedObject var model: PanelModel
    /// task-32 S8：标题行 ⚙ 打开设置窗口（与 ⌘, 同源）。
    var onOpenSettings: () -> Void = {}

    var body: some View {
        let target = PanelModel.targetContentHeight(aux: model.heightAux)
        let editor = ColorEditorView(
            model: model,
            onToggleWing: { model.toggleWing() },
            onOpenSettings: onOpenSettings
        )
        .padding(.horizontal, PanelToken.Size.panelPad)
        .padding(.bottom, PanelToken.Size.panelPad)
        // 固定内容高度，格式行减少时把空间留给 SV 色板。小屏滚动时仍保留完整布局。
        .frame(height: PanelModel.baseContentHeight)
        return Group {
            if PanelModel.isHeightCapped(model.heightAux) {
                // 审计 10：小可视区封顶后内容超出 → 整块可滚动，底部色值行仍可达。
                ScrollView(.vertical) { editor }
                    .frame(height: target, alignment: .top)
            } else {
                editor.frame(height: target, alignment: .top)
            }
        }
        .background(PanelToken.panelBackground)
    }
}

struct StudioRoot: View {
    @ObservedObject var studio: StudioSession
    @ObservedObject var model: PanelModel
    var body: some View {
        Group {
            if studio.page != .contrast {
                StudioWorkbench(studio: studio, shelf: studio.shelf, language: model.language, photos: studio.page == .image)
                    .id(studio.page)
                    .frame(minWidth: 860, minHeight: 600)
                    .toolbar(removing: .title)
                    .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                    .toolbar { StudioHeader(studio: studio, language: model.language) }
                    .ignoresSafeArea(.container, edges: .top)
            } else {
                StudioDesk(studio: studio, desk: studio.desk, source: studio.image, model: model)
            }
        }
        .alert(studioText("拾色 Studio", "ColorValue Studio"), isPresented: Binding(
            get: { studio.issue != nil }, set: { if !$0 { studio.issue = nil } }
        )) {
            Button(studioText("知道了", "OK")) { studio.issue = nil }
        } message: { Text(studio.issue ?? "") }
    }

}

struct StudioSidebar: View {
    @ObservedObject var studio: StudioSession
    @ObservedObject var desk: DeskSession
    @ObservedObject var model: PanelModel
    @ObservedObject var shelf: ColorShelf
    @ObservedObject var cards: StudioCards
    let compact: Bool
    private var current: ColorFormat.RGB { desk.current ?? model.pick }
    @State private var confirmClear = false
    @State private var savingBoard = false
    @State private var boardName = ""
    @State private var removing: StudioBoard?
    @State private var expanded: Library?

    private enum Library: String, Identifiable {
        case recent, favorites, boards, tones
        var id: String { rawValue }
        var name: String {
            switch self {
            case .recent: studioText("最近取色", "Recent")
            case .favorites: studioText("我的收藏", "Favorites")
            case .boards: studioText("我的色板", "Palettes")
            case .tones: studioText("色阶与搭配", "Shades and harmonies")
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 14) {
            HStack {
                Button {
                    expanded = .recent
                } label: {
                    HStack(spacing: 6) {
                        Text(Library.recent.name).font(StudioStyle.label)
                        Image(systemName: "chevron.right").font(StudioStyle.note)
                    }.frame(height: 28).contentShape(Rectangle())
                }.buttonStyle(.plain).help(studioText("查看全部历史", "Show all recent colors"))
                Spacer()
                if !shelf.recent.isEmpty {
                    Button { confirmClear = true } label: {
                        Image(systemName: "trash").studioIcon(studioText("清空最近取色", "Clear recent colors"))
                    }.buttonStyle(.plain).foregroundStyle(StudioStyle.muted)
                }
            }
            if shelf.recent.isEmpty {
                Text(studioText("取过的颜色会留在这里", "Sampled colors appear here"))
                    .font(StudioStyle.label).foregroundStyle(StudioStyle.muted).frame(height: 26)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 0) {
                    ForEach(shelf.visibleRecent, id: \.self) { color in
                        colorButton(color).aspectRatio(1, contentMode: .fit).clipShape(Circle())
                            .overlay(Circle().strokeBorder(StudioStyle.line).allowsHitTesting(false))
                    }
                }
            }
            Rectangle().fill(StudioStyle.line).frame(height: 1).padding(.vertical, 3)
            VStack(spacing: compact ? 2 : 6) {
                row(.favorites, "star")
                HStack(spacing: 0) {
                    row(.boards, "square.stack")
                    Button {
                        boardName = desk.name + " · " + ColorFormat.hexString(desk.board?.palette[2] ?? current)
                        savingBoard = true
                    } label: {
                        Image(systemName: "plus").studioIcon(studioText("保存当前色板", "Save palette"))
                    }.buttonStyle(.plain)
                }
                row(.tones, "circle.lefthalf.filled")
            }
            Spacer(minLength: 0)
            if let editing = cards.editingColor {
                HStack {
                    Button(studioText("更新色卡", "Update Card")) {
                        cards.finishEdit(current)
                        shelf.remember(current)
                    }.help(ColorFormat.hexString(editing) + " → " + ColorFormat.hexString(current))
                    Spacer()
                    Button { cards.finishEdit(nil) } label: { Image(systemName: "xmark") }
                        .help(studioText("取消编辑色卡", "Cancel card edit"))
                }.buttonStyle(StudioButtonStyle())
            }
            HStack {
                Menu {
                    Button(studioText("固定当前颜色", "Pin Current Color")) { cards.pin(current) }
                    Button(studioText("用色卡配色（最左为背景）", "Build Palette · Leftmost as Background")) {
                        if let seed = cards.paletteSeed { studio.derive(seed) }
                    }.disabled(cards.count < 2)
                    Button(studioText("显示全部色卡", "Show All Cards")) { cards.revealAll() }.disabled(cards.count == 0)
                    Button(studioText("关闭全部色卡", "Close All Cards")) { cards.closeAll() }.disabled(cards.count == 0)
                } label: {
                    Label(studioText("桌面色卡", "Cards") + (cards.count == 0 ? "" : "  \(cards.count)"), systemImage: "square.on.square")
                }.menuStyle(.borderlessButton).fixedSize()
                Spacer()
                Button { ColorValueApp.openSettingsWindow() } label: {
                    Image(systemName: "gearshape").studioIcon(L10n.tr("设置"))
                }.buttonStyle(.plain)
            }.foregroundStyle(StudioStyle.muted)
        }
        .popover(item: $expanded, arrowEdge: .trailing) { section in
            VStack(alignment: .leading, spacing: 14) {
                Text(section.name).font(StudioStyle.heading)
                ViewThatFits(in: .vertical) {
                    contents(section).fixedSize(horizontal: false, vertical: true)
                    ScrollView { contents(section) }
                }.frame(maxHeight: 342)
            }.padding(18).frame(width: 276).fixedSize(horizontal: true, vertical: true)
        }
        .confirmationDialog(studioText("清空最近取色？", "Clear recent colors?"), isPresented: $confirmClear) {
            Button(studioText("清空记录", "Clear"), role: .destructive) { shelf.clearRecent() }
        }
        .alert(studioText("保存色板", "Save Palette"), isPresented: $savingBoard) {
            TextField(studioText("名称", "Name"), text: $boardName)
            Button(studioText("取消", "Cancel"), role: .cancel) {}
            Button(studioText("保存", "Save")) {
                if let board = desk.board { shelf.save(board.saved(boardName.trimmingCharacters(in: .whitespacesAndNewlines))) }
            }.disabled(boardName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .confirmationDialog(studioText("删除这套色板？", "Delete this palette?"), isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { board in
            Button(studioText("删除", "Delete"), role: .destructive) { shelf.remove(board) }
        }
    }


    private func row(_ section: Library, _ icon: String) -> some View {
        Button { expanded = section } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 17).foregroundStyle(StudioStyle.muted)
                Text(section.name).font(StudioStyle.body)
                Spacer(minLength: 0)
                if section != .boards {
                    Image(systemName: "chevron.right").font(StudioStyle.note).foregroundStyle(StudioStyle.muted)
                }
            }.frame(height: 32).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    @ViewBuilder private func contents(_ section: Library) -> some View {
        switch section {
        case .recent, .favorites:
            let colors = section == .recent ? shelf.recent : shelf.favorites
            if colors.isEmpty {
                Text(section == .recent ? studioText("还没有取过颜色", "No recent colors")
                     : studioText("右键点配色中的色块即可收藏。", "Right-click a swatch to add a favorite."))
                    .font(StudioStyle.body).foregroundStyle(StudioStyle.muted)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                    ForEach(colors, id: \.self) { color in
                        colorButton(color).frame(height: 32).clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(StudioStyle.line).allowsHitTesting(false))
                    }
                }
            }
        case .boards:
            if shelf.boards.isEmpty {
                Text(studioText("点「我的色板」旁的 + 保存当前配色。", "Use + beside Palettes to save the current colors."))
                    .font(StudioStyle.body).foregroundStyle(StudioStyle.muted)
            }
            VStack(spacing: 6) {
                ForEach(shelf.boards) { board in
                    Button {
                        desk.restore(board)
                        expanded = nil
                    } label: {
                        HStack {
                            if let rgb = ColorFormat.parseHex(board.hex) {
                                Circle().fill(Color(rgb)).frame(width: 20, height: 20)
                            }
                            Text(board.name).font(StudioStyle.body).lineLimit(1)
                            Spacer()
                        }.frame(height: 30).contentShape(Rectangle())
                    }.buttonStyle(.plain).contextMenu {
                        Button(studioText("删除色板…", "Delete Palette…"), role: .destructive) {
                            expanded = nil
                            removing = board
                        }
                    }
                }
            }
        case .tones:
            VStack(alignment: .leading, spacing: 8) {
                Text(studioText("色阶", "Shades")).font(StudioStyle.label)
                strip(PaletteEngine.tints(current))
                ForEach(PaletteEngine.harmony(current), id: \.title) { group in
                    Text(L10n.tr(group.title)).font(StudioStyle.label)
                    strip(group.items)
                }
            }
        }
    }

    private func strip(_ items: [(label: String, color: ColorFormat.RGB)]) -> some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in colorButton(items[index].color).frame(height: 27) }
        }.clipShape(RoundedRectangle(cornerRadius: 5))
    }

    private func colorButton(_ color: ColorFormat.RGB) -> some View {
        let hex = ColorFormat.hexString(color)
        return Button { studio.select(color); expanded = nil } label: { Color(color).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(studioText("替换", "Replace ") + DeskPalette.role(desk.selected) + " · " + hex).accessibilityLabel(hex).draggable(hex)
            .contextMenu {
                Button(studioText("复制 HEX", "Copy HEX")) { model.copy("library", hex) }
                Button(studioText("固定到桌面", "Pin to Desktop")) { cards.pin(color) }
                Button(studioText("与当前色比较", "Compare with Current")) { studio.compare(color, current) }
                Button(shelf.favorites.contains(color) ? studioText("取消收藏", "Unstar") : studioText("收藏", "Star")) {
                    shelf.favorite(color)
                }
            }
    }
}
