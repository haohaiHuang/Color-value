import SwiftUI

// MARK: - S8 设置窗口（task-32；真机反馈改版：外观 / 语言 / 色值格式全收进来）

/// 「设置」窗口（宽 `settingsWindow.width` 360，⌘, + 标题行 ⚙ 共用）：
/// 标题「设置」→ 外观（跟随系统 / 亮色 / 暗色）→ 语言（中文 / English）
/// → 启动时打开 → 色值格式（8 行，仅勾选，不排序）→ 底部状态「已勾选 n / 8」。
/// 勾选至少保留 1 项、最多 5 项（锁定时置灰）。
struct SettingsView: View {
    @ObservedObject var model: PanelModel

    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("language") private var language = "zh"
    @AppStorage(LaunchDestination.key) private var launchDestination = LaunchDestination.picker.rawValue
    @State private var hovering: String?

    // 计算属性：切语言后 body 重算才会取到新译文（存量 let 只算一次，真机踩到）。
    private var appearanceOptions: [(value: String, title: String)] {
        [
            ("system", L10n.tr("跟随系统")),
            ("light", L10n.tr("亮色")),
            ("dark", L10n.tr("暗色"))
        ]
    }

    private var languageOptions: [(value: String, title: String)] {
        [("zh", "中文"), ("en", "English")]
    }

    private var launchDestinationOptions: [(value: String, title: String)] {
        [
            (LaunchDestination.picker.rawValue, language == "en" ? "ColorValue" : "拾色"),
            (LaunchDestination.studio.rawValue, "Studio")
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            content
        }
        .frame(
            width: PanelToken.Component.settingsWindow.width,
            height: PanelToken.Component.settingsWindow.height
        )
        .background(PanelToken.Component.settingsWindow.background.ignoresSafeArea())
        .task {
            // 本会话首次打开时把默认值落盘（@AppStorage 首帧不闪默认）。
            if PanelModel.enabledFormatsStorage.isEmpty {
                PanelModel.enabledFormatsStorage =
                    PanelToken.Defaults.enabledFormats.joined(separator: ",")
                UserDefaults.standard.set(
                    PanelModel.enabledFormatsStorage,
                    forKey: PanelToken.Defaults.formatsStorageKey
                )
            }
        }
    }

    private var titleBar: some View {
        HStack {
            Spacer(minLength: 0)
            Text(L10n.tr("设置"))
                .font(PanelToken.Component.settingsWindow.titleStyle)
                .foregroundStyle(PanelToken.textPrimary)
            Spacer(minLength: 0)
        }
        .frame(height: PanelToken.Component.settingsWindow.titleBar)
        // 真机反馈：窗口自带原生红绿灯关闭按钮，右上角自绘 × 去掉。
        .overlay(alignment: .bottom) { Rectangle().fill(PanelToken.hairline).frame(height: 1) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle(L10n.tr("外观"))
            WingSegment(
                options: appearanceOptions.map {
                    WingSegmentOption(value: $0.value, label: $0.title)
                },
                selection: appearance
            ) { value in
                appearance = value
                MenuController.shared.applyAppearance(value)
            }

            sectionTitle(L10n.tr("语言")).padding(.top, PanelToken.Component.settingsWindow.sectionGap)
            WingSegment(
                options: languageOptions.map {
                    WingSegmentOption(value: $0.value, label: $0.title)
                },
                selection: language
            ) { value in
                language = value
                MenuController.shared.applyLanguage(value)
            }

            sectionTitle(L10n.tr("启动时打开")).padding(.top, PanelToken.Component.settingsWindow.sectionGap)
            WingSegment(
                options: launchDestinationOptions.map {
                    WingSegmentOption(value: $0.value, label: $0.title)
                },
                selection: launchDestination
            ) { value in
                launchDestination = value
            }

            sectionTitle(L10n.tr("色值格式")).padding(.top, PanelToken.Component.settingsWindow.sectionGap)
            Text(L10n.tr("勾选主面板显示的色值行。至少保留 1 项，最多 5 项。"))
                .font(PanelToken.Component.settingsWindow.hintStyle)
                .foregroundStyle(PanelToken.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(PanelToken.Defaults.formatOrder, id: \.self) { key in
                    formatRow(key)
                }
            }
            .padding(.top, PanelToken.Space.scale4)
            statusBar
                .padding(.top, PanelToken.Space.scale8)
        }
        .padding(.horizontal, PanelToken.Space.scale16)
        .padding(.top, PanelToken.Space.scale12)
        .padding(.bottom, PanelToken.Space.scale16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 分区标题：纯文字（真机反馈：圆角浅底条像按钮，不符合设置项规范）。
    /// 相邻设置组的间距为标题与选项间距的两倍。
    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(PanelToken.Component.settingsWindow.rowStyle)
            .foregroundStyle(PanelToken.textPrimary)
            .padding(.bottom, PanelToken.Component.settingsWindow.titleGap)
    }

    /// 8 行格式（复选框 + 名称 + 示例；真机反馈：去上移 / 下移排序，行序恒按 formatOrder）。
    private func formatRow(_ key: String) -> some View {
        let name = ColorFormat.formatName(key)
        let on = model.enabledFormats.contains(key)
        let lock = model.formatLocked(key)
        return HStack(spacing: PanelToken.Space.scale8) {
            checkbox(key: key, name: name, on: on, lock: lock)
            Text(name)
                .font(PanelToken.Component.settingsWindow.rowStyle)
                .foregroundStyle(PanelToken.textPrimary)
                .lineLimit(1)
                .frame(width: 118, alignment: .leading)
            Text(ColorFormat.formatHint(key))
                .font(PanelToken.Component.settingsWindow.hintStyle)
                .foregroundStyle(PanelToken.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PanelToken.Space.scale4)
        .frame(height: PanelToken.Component.settingsWindow.rowHeight)
        .background(
            hovering == key ? PanelToken.Component.settingsWindow.rowHover : Color.clear,
            in: RoundedRectangle(cornerRadius: 6)
        )
        .onHover { hovering = $0 ? key : nil }
    }

    private func checkbox(key: String, name: String, on: Bool, lock: Bool) -> some View {
        Button {
            model.setFormat(key, enabled: !on)
        } label: {
            ZStack {
                if on {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(PanelToken.Component.settingsWindow.checkboxOn)
                    Image(systemName: "checkmark")
                        .font(PanelToken.Typography.iconCheckbox)
                        .foregroundStyle(PanelToken.Component.settingsWindow.checkboxMark)
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(PanelToken.textTertiary, lineWidth: 1.5)
                }
            }
            .frame(
                width: PanelToken.Component.settingsWindow.checkbox,
                height: PanelToken.Component.settingsWindow.checkbox
            )
            // 未勾选时只有 stroke 无 fill：不加 contentShape 命中区只有描边（中间点不到，像「点不动」）。
            .contentShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .disabled(lock)
        .opacity(lock ? PanelToken.Component.settingsWindow.disabledOpacity : 1)
        .help(lock
            ? (on ? L10n.tr("至少保留 1 项")
                : L10n.trf("最多勾选 %@ 项", "\(PanelToken.Size.mainPanel.maxFormatCount)"))
            : "")
        .accessibilityLabel(name)
        // 审计 D2：自绘复选框把勾选状态报给无障碍（值 + toggle 语义）。
        .accessibilityValue(L10n.tr(on ? "已勾选" : "未勾选"))
        .accessibilityAddTraits(.isToggle)
    }

    /// 底部状态：仅「已勾选 n / 8」（主面板高度恒定，不再展示）。
    private var statusBar: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L10n.trf("已勾选 %@ / 8", "\(model.enabledFormats.count)"))
            Spacer(minLength: PanelToken.Space.scale8)
        }
        .font(PanelToken.Component.settingsWindow.statusStyle)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(PanelToken.textPrimary)
    }
}
