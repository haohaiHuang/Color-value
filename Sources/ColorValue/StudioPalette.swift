import SwiftUI

struct StudioPalette: View {
    @ObservedObject var studio: StudioSession
    @ObservedObject var desk: DeskSession
    @ObservedObject var model: PanelModel

    var body: some View {
        if let board = desk.board {
            VStack(spacing: 12) {
                switch studio.page {
                case .palette:
                    HStack(spacing: 8) {
                        Menu {
                            ForEach(DeskTemplate.allCases, id: \.self) { item in
                                Button {
                                    desk.template = item
                                } label: {
                                    if item == desk.template { Label(item.name, systemImage: "checkmark") }
                                    else { Text(item.name) }
                                }
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Text(desk.template.name).font(StudioStyle.heading)
                                Image(systemName: "chevron.down").font(StudioStyle.note)
                            }.frame(height: 30).contentShape(Rectangle())
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                            .help(studioText("切换模板，保留配色", "Change template without changing colors"))
                        Spacer(minLength: 0)
                        Text(studioText("点画面中的元素选色", "Click an element to edit"))
                            .font(StudioStyle.label).foregroundStyle(StudioStyle.muted).lineLimit(1)
                    }.frame(height: StudioStyle.control)
                    DeskPreview(template: desk.template, palette: board.palette) { desk.selected = $0 }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: .black.opacity(0.065), radius: 10, y: 3)
                case .image:
                    StudioCanvas(image: studio.image, desk: desk, onCompare: studio.compare)
                case .contrast:
                    comparison(board)
                }
                actions(board)
                HStack(spacing: 0) {
                    ForEach(DeskPalette.keys.indices, id: \.self) { index in
                        swatch(index, board)
                    }
                }.clipShape(RoundedRectangle(cornerRadius: StudioStyle.radius))
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func comparison(_ board: DeskSession.Board) -> some View {
        let linked = studio.checkingPalette && model.front == board.palette[4] && model.back == board.palette[0]
        var repair: ((StudioContrastPair) -> Void)?
        if studio.checkingArtwork, let pair = studio.artworkPair,
           pair.foreground == model.front, pair.background == model.back {
            repair = studio.repairArtwork
        } else if linked {
            repair = { pair in desk.applyRepair(pair) }
        }
        return StudioContrast(model: model, onUse: studio.select, onRepair: repair,
                              destination: DeskPalette.role(desk.selected), selectedColor: desk.current)
    }

    private func actions(_ board: DeskSession.Board) -> some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(DeskPalette.roles.indices, id: \.self) { index in
                    Button {
                        desk.selected = index
                    } label: {
                        let name = DeskPalette.role(index) + "   " + ColorFormat.hexString(board.palette[index])
                        if desk.selected == index { Label(name, systemImage: "checkmark") }
                        else { Text(name) }
                    }
                }
                Divider()
                lockButton(desk.selected, board)
            } label: {
                HStack(spacing: 5) {
                    Text(studio.page == .image ? studioText("选择替换色", "Choose replacement")
                         : desk.selected < 5 ? studioText("当前配色", "Palette") : DeskPalette.role(desk.selected))
                        .font(StudioStyle.label)
                    Image(systemName: "chevron.down").font(StudioStyle.note)
                }.frame(height: 30)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(studioText("选择要改的颜色", "Choose a color to edit"))

            Picker(studioText("明暗方案", "Appearance"), selection: Binding(
                get: { board.mode }, set: desk.switchMode
            )) {
                Image(systemName: "sun.max").accessibilityLabel(studioText("浅色方案", "Light palette")).tag(PaletteEngine.Mode.light)
                Image(systemName: "moon").accessibilityLabel(studioText("深色方案", "Dark palette")).tag(PaletteEngine.Mode.dark)
            }.labelsHidden().pickerStyle(.segmented).frame(width: 68)
            Spacer(minLength: 0)
            if studio.page == .palette {
                let result = Contrast.evaluate(fg: board.palette[4], bg: board.palette[0])
                Button {
                    if result.normalAA {
                        studio.navigate(.contrast)
                    } else {
                        let pair = StudioContrastPair(foreground: board.palette[4], background: board.palette[0])
                        if case .suggestion(let fix) = StudioContrastRepair.suggest(pair, target: 4.5, adjusting: .foreground) {
                            desk.applyRepair(fix)
                        } else { studio.navigate(.contrast) }
                    }
                } label: {
                    Label((result.normalAA ? studioText("正文 ", "Text ") : studioText("修复文字 ", "Fix text ")) + Contrast.ratioText(result),
                          systemImage: result.normalAA ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(StudioStyle.label.monospacedDigit()).lineLimit(1)
                }.buttonStyle(.plain).help(result.normalAA ? studioText("检查文字与背景", "Check text against background")
                                          : studioText("保持背景，只调整文字至正文 AA", "Adjust only text to meet AA"))
            }
        }
    }

    private func lockButton(_ index: Int, _ board: DeskSession.Board) -> some View {
        let locked = board.locks.contains(PanelModel.fillKey(board.mode, DeskPalette.roles[index]))
        return Button(locked ? studioText("解锁此颜色", "Unlock color") : studioText("重新配色时保留此颜色", "Keep color when generating")) {
            desk.toggleLock(index)
        }
    }

    private func swatch(_ index: Int, _ board: DeskSession.Board) -> some View {
        let color = board.palette[index]
        let hex = ColorFormat.hexString(color)
        let key = "role-\(index)-" + hex
        let selected = desk.selected == index
        let locked = board.locks.contains(PanelModel.fillKey(board.mode, DeskPalette.roles[index]))
        return VStack(spacing: 0) {
            Button { desk.selected = index } label: {
                HStack(spacing: 4) {
                    if selected { Image(systemName: "checkmark").font(StudioStyle.note.bold()) }
                    Text(DeskPalette.role(index)).font(StudioStyle.label).lineLimit(1).minimumScaleFactor(0.85)
                    if locked { Image(systemName: "lock.fill").font(StudioStyle.note) }
                }.swatchReadout(color)
                    .frame(maxWidth: .infinity).frame(height: 36).padding(.top, 3).contentShape(Rectangle())
            }.accessibilityAddTraits(selected ? .isSelected : [])
            Button {
                model.copy(key, hex)
                studio.shelf.remember(color)
            } label: {
                Text(model.copiedKey == key ? studioText("已复制", "Copied") : hex)
                    .font(StudioStyle.number).lineLimit(1).minimumScaleFactor(0.9)
                    .swatchReadout(color)
                    .frame(maxWidth: .infinity).frame(height: 26).padding(.bottom, 6)
                    .contentShape(Rectangle())
            }.help(studioText("复制 ", "Copy ") + hex)
        }
        .buttonStyle(.plain).foregroundStyle(DeskPalette.ink(color)).background(Color(color))
        .overlay(alignment: .bottom) {
            if selected { Capsule().fill(DeskPalette.ink(color)).frame(width: 24, height: 3).padding(.bottom, 3).allowsHitTesting(false) }
        }
        .contextMenu {
            lockButton(index, board)
            Button(studioText("固定到桌面", "Pin to desktop")) { studio.cards.pin(color) }
            Button(studio.shelf.favorites.contains(color) ? studioText("取消收藏", "Unstar") : studioText("收藏", "Star")) {
                studio.shelf.favorite(color)
            }
            Button(studioText("检查文字和背景", "Check text and background")) { studio.navigate(.contrast) }
        }
    }
}
