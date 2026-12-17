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
        .padding(PanelToken.Size.panelPad)
        return Group {
            if PanelModel.isHeightCapped(model.heightAux) {
                // 审计 10：小可视区封顶后内容超出 → 整块可滚动，底部色值行仍可达。
                ScrollView(.vertical) { editor }
                    .frame(height: target, alignment: .top)
            } else {
                editor.frame(height: target, alignment: .top)
            }
        }
        // 原型：白卡片浮在页面底色上；窗口即面板，铺白底。
        .background(PanelToken.panelBackground)
    }
}
