import SwiftUI

struct StudioEditor: View {
    @ObservedObject var desk: DeskSession
    @ObservedObject var model: PanelModel
    let page: StudioPage
    var onSave: (ColorFormat.RGB) -> Void

    @State private var edit: EditState?
    @State private var savedColor: ColorFormat.RGB?
    @State private var showsTuning = false
    @State private var draftRevision = 0

    private struct Selection: Equatable {
        let documentID: UUID
        let mode: PaletteEngine.Mode
        let index: Int
        let palette: DeskPalette

        var color: ColorFormat.RGB { palette[index] }
    }

    private struct EditState {
        var selection: Selection
        var original: ColorFormat.RGB
        var value: StudioColor.OKLCH
        var mapped: StudioColor.Mapping

        init(_ selection: Selection, color: ColorFormat.RGB? = nil) {
            self.selection = selection
            let rgb = color ?? selection.color
            original = rgb
            value = StudioColor.OKLCH(rgb)
            mapped = StudioColor.Mapping(rgb: rgb, isInGamut: true)
        }
    }

    private var selection: Selection? {
        guard let board = desk.board, DeskPalette.roles.indices.contains(desk.selected) else { return nil }
        return Selection(documentID: board.document.id, mode: board.mode, index: desk.selected, palette: board.palette)
    }

    var body: some View {
        Group {
            if let selection {
                let state = edit.flatMap { $0.selection == selection ? $0 : nil } ?? EditState(selection)
                editor(state)
                    .id(draftRevision)
            } else {
                Text(studioText("选择一个颜色开始调整", "Select a color to adjust"))
                    .font(.subheadline)
                    .foregroundStyle(StudioStyle.muted)
            }
        }
        .onChange(of: selection) { _, next in
            if next != edit?.selection {
                edit = nil
                savedColor = nil
                showsTuning = false
                draftRevision += 1
            } else if next?.color != savedColor {
                savedColor = nil
            }
        }
    }

    private func editor(_ state: EditState) -> some View {
        let role = DeskPalette.role(state.selection.index)
        let color = state.mapped.rgb
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(studioText("调整", "Edit ") + role).font(StudioStyle.heading)
                    Spacer()
                    Button {
                        onSave(color)
                        savedColor = color
                    } label: {
                        Image(systemName: savedColor == color ? "checkmark" : "square.and.arrow.down")
                            .studioIcon(studioText("保存到最近取色", "Save to recent colors"))
                    }.buttonStyle(.plain).foregroundStyle(StudioStyle.muted)
                }
                Text(page == .palette ? desk.template.usage(DeskPalette.roles[state.selection.index])
                     : page == .image ? studioText("局部换色使用这个颜色", "Used for photo recoloring")
                     : studioText("调整色板中的颜色", "Edit the palette color"))
                    .font(StudioStyle.label).foregroundStyle(StudioStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            comparison(state)
            HStack(spacing: 8) {
                StudioColorField(
                    color: color,
                    label: studioText("色值（HEX、RGB、HSL 或 OKLCH）", "Color value (HEX, RGB, HSL or OKLCH)"),
                    onSet: { setColor($0, from: state) }
                )
                let key = "editor-hex-" + ColorFormat.hexString(color)
                Button { model.copy(key, ColorFormat.hexString(color)) } label: {
                    Image(systemName: model.copiedKey == key ? "checkmark" : "doc.on.doc")
                        .studioIcon(studioText("复制 HEX", "Copy HEX"))
                }.buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(studioText("微调", "Adjust")).font(StudioStyle.label)
                    Spacer()
                    Button { showsTuning.toggle() } label: {
                        Label(studioText("描述调色", "Adjust by text"), systemImage: "text.bubble")
                            .font(StudioStyle.label).frame(height: 30).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(StudioStyle.ink)
                    .popover(isPresented: $showsTuning, arrowEdge: .bottom) {
                        StudioTuningPopover(source: state.value) { value in
                            update(value, from: state)
                            showsTuning = false
                        }
                    }
                }
                ForEach(StudioColorAxis.allCases) { axis in
                    StudioAxisRow(axis: axis, color: state.value, onChange: { number in
                        var value = state.value
                        axis.write(number, to: &value)
                        update(value, from: state)
                    }, onEditingChanged: { editing in
                        if editing { desk.beginEditing() } else { desk.finishDrag() }
                    })
                }

                if !state.mapped.isInGamut {
                    Label(studioText("超出 sRGB，已降低色度", "Outside sRGB · chroma reduced"), systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(StudioStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }

            Menu {
                ForEach(model.enabledFormats, id: \.self) { key in
                    let name = ColorFormat.formatName(key)
                    let value = StudioColor.copyString(key, color)
                    Button(name + "    " + ColorFormat.valueString(key, color)) { model.copy("studio-format", value) }
                }
            } label: {
                HStack {
                    Image(systemName: model.copiedKey == "studio-format" ? "checkmark" : "doc.on.doc")
                    Text(model.copiedKey == "studio-format" ? studioText("已复制", "Copied") : studioText("复制其他格式", "Copy as"))
                    Spacer()
                    Image(systemName: "chevron.down").font(StudioStyle.note)
                }.font(StudioStyle.label).frame(height: 30).contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden)
        }
    }

    private func comparison(_ state: EditState) -> some View {
        let changed = state.original != state.mapped.rgb || !state.mapped.isInGamut
        return HStack(spacing: 0) {
            if changed {
                Button { apply(EditState(state.selection, color: state.original)) } label: {
                    Color(state.original)
                        .overlay {
                            Label(studioText("还原", "Reset"), systemImage: "arrow.uturn.backward")
                                .font(StudioStyle.label).swatchReadout(state.original)
                        }
                }.buttonStyle(.plain).frame(width: 82)
                    .help(studioText("还原原色 ", "Restore ") + ColorFormat.hexString(state.original))
            }
            Color(state.mapped.rgb).accessibilityLabel(ColorFormat.hexString(state.mapped.rgb))
        }
        .frame(minHeight: 64, idealHeight: 106, maxHeight: 146)
        .clipShape(RoundedRectangle(cornerRadius: StudioStyle.radius))
        .overlay(RoundedRectangle(cornerRadius: StudioStyle.radius).strokeBorder(StudioStyle.line).allowsHitTesting(false))
    }

    private func setColor(_ input: StudioColor.Input, from state: EditState) {
        let mapping = input.mapping
        var next = EditState(state.selection, color: mapping.rgb)
        if case .oklch(let requested) = input {
            next.value = requested
            next.mapped = mapping
        }
        next.original = state.original
        apply(next)
    }

    private func update(_ value: StudioColor.OKLCH, from state: EditState) {
        var next = state
        next.value = value
        next.mapped = StudioColor.map(value)
        apply(next)
    }

    private func apply(_ state: EditState) {
        // Ignore callbacks from controls belonging to a previously selected role.
        guard let selection, selection.documentID == state.selection.documentID,
              selection.mode == state.selection.mode, selection.index == state.selection.index else { return }
        desk.editColor(state.mapped.rgb)
        guard let selection = self.selection else { return }
        var next = state
        next.selection = selection
        edit = next
    }
}

private struct StudioTuningPopover: View {
    let source: StudioColor.OKLCH
    var onApply: (StudioColor.OKLCH) -> Void

    @State private var prompt = ""
    @State private var interpretation: Interpretation?
    @State private var interpretationFailed = false
    @State private var interpretationTask: Task<Void, Never>?

    private struct Interpretation {
        let prompt: String
        let source: StudioColor.OKLCH
        let rules: String
    }

    var body: some View {
        let direct = StudioTuning.preview(prompt, from: source)
        let rules = interpretation.flatMap { reply in
            reply.prompt == prompt && reply.source == source ? reply.rules : nil
        }
        let result = rules.map { StudioTuning.preview($0, from: source) } ?? direct

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(studioText("按描述调色", "Adjust by Text"))
                    .font(.headline)
                Spacer()
                Text(rules == nil
                     ? studioText("本地规则", "Local rules")
                     : studioText("端侧解读 · 规则校验", "On-device · rule-checked"))
                    .font(.caption)
                    .foregroundStyle(StudioStyle.muted)
            }
            TextField(studioText("例如：柔和一点，适合白底正文", "e.g. Softer, for body text on white"), text: $prompt)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(studioText("调色描述", "Color adjustment description"))

            switch result {
            case .empty:
                note(studioText("可组合柔和、鲜艳、提亮、加深、偏暖、偏冷与白底或黑底正文 AA / AAA。",
                                "Combine softer, vivid, brighter, darker, warmer, or cooler with body AA / AAA on white or black."))
            case .unknown:
                note(studioText("未识别这段描述。试试「提亮」或「柔和一点，适合白底正文 AAA」。",
                                "Unrecognized description. Try “brighter” or “softer, body text AAA on white.”"))
                if StudioAssistant.available {
                    HStack {
                        Button(studioText("端侧解读", "Interpret on device")) { interpret() }
                            .disabled(interpretationTask != nil)
                        if interpretationTask != nil {
                            ProgressView().controlSize(.small)
                                .accessibilityLabel(studioText("正在解读", "Interpreting"))
                        }
                    }
                    if interpretationFailed {
                        note(studioText("这段描述还无法转换为调色规则。", "This description could not be converted to color rules."))
                    }
                }
            case .conflicting:
                note(studioText("描述包含相反的方向。请为每项调整保留一个方向，并选定一个背景。",
                                "The directions conflict. Choose one direction per adjustment and one background."))
            case .needsBackground:
                note(studioText("请补充「白底」或「黑底」，以检查正文对比度。",
                                "Add “on white” or “on black” to check body text contrast."))
            case .unavailable:
                note(studioText("当前目标无法达成。", "This target cannot be reached."))
            case .proposal(let proposal):
                preview(proposal)
            }
        }
        .padding(14)
        .frame(width: 320)
        .onChange(of: prompt) { _, _ in resetInterpretation() }
        .onChange(of: source) { _, _ in resetInterpretation() }
        .onDisappear { resetInterpretation() }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(StudioStyle.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func preview(_ proposal: StudioTuning.Proposal) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(proposal.color))
                    .strokeBorderOverlay(radius: 5)
                    .frame(width: 36, height: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(studioText("预览", "Preview"))
                        .font(.caption)
                        .foregroundStyle(StudioStyle.muted)
                    Text(ColorFormat.hexString(proposal.color))
                        .font(.system(.body, design: .monospaced).weight(.medium))
                        .foregroundStyle(StudioStyle.ink)
                }
                Spacer()
                if proposal.value == source {
                    Text(studioText("色值未变", "Color unchanged"))
                        .font(.caption)
                        .foregroundStyle(StudioStyle.muted)
                }
                Button(studioText("采用", "Apply")) { onApply(proposal.value) }
                    .buttonStyle(.borderedProminent)
                    .disabled(proposal.value == source)
            }

            if let comparison = proposal.comparison {
                let white = comparison.background.r == 255
                let level = comparison.target == Contrast.normalAAA ? "AAA" : "AA"
                let ratio = Contrast.ratioText(Contrast.evaluate(fg: proposal.color, bg: comparison.background))
                note(white
                     ? studioText("对白底 \(ratio) · 正文 \(level)", "On white \(ratio) · Body \(level)")
                     : studioText("对黑底 \(ratio) · 正文 \(level)", "On black \(ratio) · Body \(level)"))
            }
        }
    }

    private func interpret() {
        let request = prompt
        let startingColor = source
        interpretationFailed = false
        interpretationTask = Task { @MainActor in
            let result = await StudioAssistant.interpret(request, color: StudioColor.map(startingColor).rgb)
            guard !Task.isCancelled else { return }
            interpretationTask = nil
            if let result, case .proposal = StudioTuning.preview(result, from: startingColor) {
                interpretation = Interpretation(prompt: request, source: startingColor, rules: result)
            } else {
                interpretationFailed = true
            }
        }
    }

    private func resetInterpretation() {
        interpretationTask?.cancel()
        interpretationTask = nil
        interpretation = nil
        interpretationFailed = false
    }
}

private enum StudioColorAxis: String, CaseIterable, Identifiable {
    case lightness, chroma, hue

    var id: Self { self }

    var label: String {
        switch self {
        case .lightness: studioText("明度", "Lightness")
        case .chroma: studioText("色度", "Chroma")
        case .hue: studioText("色相", "Hue")
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .lightness: 0...100
        case .chroma: 0...StudioColor.maximumChroma
        case .hue: 0...360
        }
    }

    var unit: String {
        switch self {
        case .lightness: "%"
        case .chroma: ""
        case .hue: "°"
        }
    }

    var step: Double {
        switch self {
        case .lightness: 1
        case .chroma: 0.005
        case .hue: 1
        }
    }

    func read(_ value: StudioColor.OKLCH) -> Double {
        switch self {
        case .lightness: value.lightness * 100
        case .chroma: value.chroma
        case .hue: value.hue
        }
    }

    func write(_ number: Double, to value: inout StudioColor.OKLCH) {
        switch self {
        case .lightness: value.lightness = number / 100
        case .chroma: value.chroma = number
        case .hue: value.hue = number
        }
    }

    func format(_ number: Double) -> String {
        String(format: self == .chroma ? "%.4f" : "%.2f", number)
    }

    func gradient(for current: StudioColor.OKLCH) -> LinearGradient {
        let colors = (0...16).map { index in
            var sample = current
            write(Double(index) / 16 * range.upperBound, to: &sample)
            return Color(StudioColor.map(sample).rgb)
        }
        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }
}

private struct StudioAxisRow: View {
    let axis: StudioColorAxis
    let color: StudioColor.OKLCH
    var onChange: (Double) -> Void
    var onEditingChanged: (Bool) -> Void

    @State private var dragging = false
    @State private var draft: String?
    @FocusState private var editing: Bool

    private var number: Double { axis.read(color) }
    private var shown: String { draft ?? axis.format(number) }
    private var invalid: Bool { draft.map { parse($0) == nil } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(axis.label)
                    .font(StudioStyle.label)
                    .foregroundStyle(StudioStyle.muted)
                Spacer()
                TextField(axis.label, text: Binding(
                    get: { shown },
                    set: { text in
                        draft = text
                        if let value = parse(text) { onChange(value) }
                    }
                ))
                .labelsHidden()
                .accessibilityLabel(axis.label)
                .font(StudioStyle.number)
                .foregroundStyle(StudioStyle.ink)
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.plain)
                .padding(.horizontal, 4)
                .frame(width: 70, height: 24)
                .background(StudioStyle.raised, in: RoundedRectangle(cornerRadius: 4))
                .overlay {
                    if invalid { RoundedRectangle(cornerRadius: 4).strokeBorder(.red, lineWidth: 1) }
                }
                .focused($editing)
                .onSubmit { if !invalid { editing = false } }

                if !axis.unit.isEmpty {
                    Text(axis.unit)
                        .font(StudioStyle.label)
                        .foregroundStyle(StudioStyle.muted)
                }
            }

            slider
        }
        .onChange(of: editing) { _, focused in
            if !focused { draft = nil }
        }
        .onChange(of: number) { _, value in
            if let draft, let typed = parse(draft), abs(typed - value) > 0.00000001 {
                self.draft = nil
            }
        }
    }

    private var slider: some View {
        GeometryReader { geometry in
            let inset = 8.0
            let travel = max(1, geometry.size.width - 2 * inset)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(axis.gradient(for: color))
                    .overlay { Capsule().strokeBorder(.primary.opacity(0.12), lineWidth: 1) }
                    .frame(height: 8)
                    .padding(.horizontal, inset / 2)
                Circle()
                    .fill(.white)
                    .overlay { Circle().strokeBorder(.black.opacity(0.16)) }
                    .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
                    .frame(width: 16, height: 16)
                    .position(x: inset + travel * number / axis.range.upperBound, y: geometry.size.height / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    if !dragging {
                        dragging = true
                        onEditingChanged(true)
                    }
                    draft = nil
                    onChange(clamped((gesture.location.x - inset) / travel * axis.range.upperBound))
                }
                .onEnded { _ in finishDrag() })
            .onDisappear { finishDrag() }
        }
        .frame(height: 22)
        .focusable()
        .onKeyPress(.leftArrow) { increment(-1); return .handled }
        .onKeyPress(.rightArrow) { increment(1); return .handled }
        .accessibilityElement()
        .accessibilityLabel(axis.label)
        .accessibilityValue(axis.format(number) + axis.unit)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: increment(1)
            case .decrement: increment(-1)
            @unknown default: break
            }
        }
    }

    private func finishDrag() {
        guard dragging else { return }
        dragging = false
        onEditingChanged(false)
    }

    private func parse(_ text: String) -> Double? {
        let numeric = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let value = StudioColor.number(numeric[...]), axis.range.contains(value) else { return nil }
        return value
    }

    private func clamped(_ value: Double) -> Double {
        min(axis.range.upperBound, max(axis.range.lowerBound, value))
    }

    private func increment(_ direction: Double) {
        draft = nil
        onChange(clamped(number + direction * axis.step))
    }
}

private struct StudioColorField: View {
    let color: ColorFormat.RGB
    let label: String
    var onSet: (StudioColor.Input) -> Void

    @State private var draft: String?
    @FocusState private var focused: Bool

    var body: some View {
        let invalid = draft.map { StudioColor.parseInput($0) == nil } ?? false
        TextField(label, text: Binding(
            get: { draft ?? ColorFormat.hexString(color) },
            set: { text in
                draft = text
                if let input = StudioColor.parseInput(text) { onSet(input) }
            }
        ))
        .labelsHidden()
        .accessibilityLabel(label)
        .font(.system(size: 15, weight: .medium, design: .monospaced))
        .foregroundStyle(StudioStyle.ink)
        .textFieldStyle(.plain)
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(StudioStyle.raised, in: RoundedRectangle(cornerRadius: 5))
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(invalid ? Color.red : focused ? StudioStyle.muted : .clear, lineWidth: 1)
        }
        .help(invalid ? studioText("无法读取此不透明色值", "Enter a valid opaque color") : label)
        .focused($focused)
        .onSubmit { if !invalid { focused = false } }
        .onChange(of: focused) { _, active in
            if !active { draft = nil }
        }
        .onChange(of: color) { _, next in
            if let draft, StudioColor.parse(draft) != next { self.draft = nil }
        }
    }
}

struct StudioContrast: View {
    @ObservedObject var model: PanelModel
    var onUse: (ColorFormat.RGB) -> Void
    var onRepair: ((StudioContrastPair) -> Void)? = nil
    var destination: String = ""
    var selectedColor: ColorFormat.RGB? = nil

    @State private var adjusting: StudioContrastRepair.Adjustment = .foreground
    @State private var target: Target = .bodyAA
    @State private var showsPreview = true
    @State private var undo: AppliedRepair?
    @State private var calculated: CachedRepair?

    private struct Request: Equatable {
        let pair: StudioContrastPair
        let target: Target
        let adjusting: StudioContrastRepair.Adjustment
    }

    private struct CachedRepair {
        let request: Request
        let value: StudioContrastRepair.Result
    }

    private struct AppliedRepair {
        let previous: StudioContrastPair
        let applied: StudioContrastPair
    }

    private enum Target: String, CaseIterable, Identifiable {
        case graphicsAndLargeAA, bodyAA, bodyAAA

        var id: Self { self }

        var label: String {
            switch self {
            case .graphicsAndLargeAA: studioText("大字 AA / 图形", "Large AA / Graphics")
            case .bodyAA: studioText("正文 AA", "Body AA")
            case .bodyAAA: studioText("正文 AAA", "Body AAA")
            }
        }

        var ratio: Double {
            switch self {
            case .graphicsAndLargeAA: Contrast.graphics
            case .bodyAA: Contrast.normalAA
            case .bodyAAA: Contrast.normalAAA
            }
        }
    }

    private var pair: StudioContrastPair {
        StudioContrastPair(foreground: model.front, background: model.back)
    }

    var body: some View {
        let current = pair
        let request = Request(pair: current, target: target, adjusting: adjusting)
        let result = calculated?.request == request ? calculated?.value : nil
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(studioText("对比度", "Contrast"))
                        .font(.title2.weight(.semibold))
                    Text(onRepair != nil
                         ? studioText("采用修复将更新方案文字和背景。", "Repairs update the board text and background.")
                         : studioText("独立检测", "Independent check"))
                        .font(.caption)
                        .foregroundStyle(StudioStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                samples(current, result: result)
                controls
                Divider()
                repair(current, result: result)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: request, initial: true) { _, next in
            calculated = CachedRepair(
                request: next,
                value: StudioContrastRepair.suggest(next.pair, target: next.target.ratio, adjusting: next.adjusting)
            )
        }
        .onChange(of: pair) { _, next in
            if next != undo?.applied { undo = nil }
        }
        .onChange(of: onRepair != nil) { _, _ in undo = nil }
    }

    private func samples(_ current: StudioContrastPair, result: StudioContrastRepair.Result?) -> some View {
        let applied = undo.flatMap { $0.applied == current ? $0 : nil }
        let proposal: StudioContrastPair? = if case .suggestion(let value) = result, showsPreview { value } else { nil }
        let displayedRatio = (proposal ?? current).ratio
        let showBeforeAfter = proposal == nil && applied != nil
        let gradesLabel = proposal == nil
            ? studioText("当前配色等级", "Current WCAG Results")
            : studioText("预览配色等级", "Preview WCAG Results")

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                preview(
                    title: showBeforeAfter ? studioText("修复前", "Before repair") : studioText("当前配色", "Current"),
                    pair: showBeforeAfter ? applied?.previous ?? current : current
                )
                if let proposal {
                    preview(title: studioText("修复预览", "Repair preview"), pair: proposal)
                } else if showBeforeAfter {
                    preview(title: studioText("采用后", "After repair"), pair: current)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(gradesLabel)
                    .font(.caption)
                    .foregroundStyle(StudioStyle.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 6)], spacing: 6) {
                    grade(studioText("正文 AA", "Body AA"), displayedRatio >= Contrast.normalAA)
                    grade(studioText("正文 AAA", "Body AAA"), displayedRatio >= Contrast.normalAAA)
                    grade(studioText("大字 AA", "Large AA"), displayedRatio >= Contrast.largeAA)
                    grade(studioText("大字 AAA", "Large AAA"), displayedRatio >= Contrast.largeAAA)
                    grade(studioText("图形", "Graphics"), displayedRatio >= Contrast.graphics)
                }
            }
        }
    }

    private func preview(title: String, pair: StudioContrastPair) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Text(Contrast.ratioText(Contrast.evaluate(fg: pair.foreground, bg: pair.background)))
                    .font(.system(.subheadline, design: .monospaced).weight(.medium))
                    .foregroundStyle(StudioStyle.ink)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("Aa")
                    .font(.system(size: 40, weight: .semibold))
                    .accessibilityHidden(true)
                Text(studioText("大字示例", "Large text sample"))
                    .font(.system(size: 18))
                Label(studioText("正文与图标", "Body text and icon"), systemImage: "circle.lefthalf.filled")
                    .font(.system(size: 14))
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 131, alignment: .leading)
            .foregroundStyle(Color(pair.foreground))
            .background(Color(pair.background), in: RoundedRectangle(cornerRadius: 8))
            .strokeBorderOverlay()
            Text("\(ColorFormat.hexString(pair.foreground)) / \(ColorFormat.hexString(pair.background))")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(StudioStyle.ink)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func grade(_ label: String, _ passed: Bool) -> some View {
        Label(label, systemImage: passed ? "checkmark.circle.fill" : "xmark.circle")
            .font(.caption.weight(.medium))
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(.quaternary.opacity(0.34), in: RoundedRectangle(cornerRadius: 5))
            .foregroundStyle(StudioStyle.ink)
            .accessibilityValue(passed ? studioText("通过", "Pass") : studioText("未通过", "Fail"))
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(studioText("前景与背景", "Foreground and Background"))
                    .font(.headline)
                Spacer()
                Button {
                    undo = nil
                    setPair(StudioContrastPair(foreground: model.back, background: model.front))
                } label: {
                    Label(studioText("交换", "Swap"), systemImage: "arrow.left.arrow.right")
                }
                .accessibilityLabel(studioText("交换前景和背景", "Swap foreground and background"))
            }
            HStack(alignment: .top, spacing: 10) {
                slot(.front, title: studioText("前景", "Foreground"))
                slot(.back, title: studioText("背景", "Background"))
            }
        }
    }

    private func slot(_ mode: EditorMode, title: String) -> some View {
        let color = model.slot(mode)
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(StudioStyle.muted)
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(color))
                    .strokeBorderOverlay(radius: 5)
                    .frame(width: 29, height: 29)
                StudioColorField(color: color, label: title) { model.setSlot(mode, $0.mapping.rgb) }
            }
            slotActions(mode, title: title, color: color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func slotActions(_ mode: EditorMode, title: String, color: ColorFormat.RGB) -> some View {
        let sample = Button { SystemSample.start(model, mode: mode) } label: {
            Image(systemName: "eyedropper")
        }
        .disabled(model.sampling)
        .help(studioText("从屏幕取色", "Sample the screen"))
        .accessibilityLabel(studioText("从屏幕取\(title)色", "Sample \(title.lowercased()) from screen"))
        let fill = Button {
            model.setSlot(mode, selectedColor ?? model.pick)
        } label: {
            Text(destination.isEmpty ? studioText("填入当前", "Use Pick") : studioText("填入\(destination)", "Use \(destination)"))
        }
        .accessibilityLabel(studioText("用当前颜色填入\(title)", "Fill \(title.lowercased()) from the current color"))
        let replace = Button { onUse(color) } label: {
            Text(destination.isEmpty ? studioText("调色", "Edit Color") : studioText("替换\(destination)", "Replace \(destination)"))
        }
        .accessibilityLabel(destination.isEmpty
            ? studioText("调校\(title)色", "Edit \(title.lowercased()) color")
            : studioText("用\(title)替换\(destination)", "Replace \(destination) with \(title.lowercased())"))

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
                sample
                fill
                replace
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    sample
                    fill
                }
                replace
            }
        }
        .controlSize(.small)
    }

    private func repair(_ current: StudioContrastPair, result: StudioContrastRepair.Result?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(studioText("对比修复", "Contrast Repair"))
                    .font(.headline)
                Spacer()
                Picker(studioText("修复目标", "Repair target"), selection: $target) {
                    ForEach(Target.allCases) { value in
                        Text(value.label).tag(value)
                    }
                }
                .labelsHidden()
            }

            Picker(studioText("调整范围", "Colors to adjust"), selection: $adjusting) {
                Text(studioText("固定背景", "Lock BG")).tag(StudioContrastRepair.Adjustment.foreground)
                Text(studioText("固定前景", "Lock FG")).tag(StudioContrastRepair.Adjustment.background)
                Text(studioText("两色都调整", "Adjust Both")).tag(StudioContrastRepair.Adjustment.both)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 8) {
                switch result {
                case nil:
                    EmptyView()
                case .passes:
                    Label(studioText("当前配色已达标", "Current colors meet the target"), systemImage: "checkmark.circle")
                        .font(.caption)
                        .foregroundStyle(StudioStyle.muted)
                case .unavailable:
                    Label(studioText("当前锁定条件下无法达标", "The locked color cannot reach this target"), systemImage: "lock")
                        .font(.caption)
                        .foregroundStyle(StudioStyle.muted)
                case .suggestion(let proposed):
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        Button(showsPreview ? studioText("隐藏预览", "Hide Preview") : studioText("预览建议", "Preview Repair")) {
                            showsPreview.toggle()
                        }
                        Button(studioText("采用建议", "Apply Repair")) {
                            undo = AppliedRepair(previous: current, applied: proposed)
                            setPair(proposed, repairing: true)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                if let undo, undo.applied == current {
                    Button(studioText("撤销修复", "Undo Repair")) {
                        self.undo = nil
                        setPair(undo.previous, repairing: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }

    private func setPair(_ colors: StudioContrastPair, repairing: Bool = false) {
        if repairing { onRepair?(colors) }
        model.setSlot(.front, colors.foreground)
        model.setSlot(.back, colors.background)
    }
}

private extension View {
    func strokeBorderOverlay(radius: CGFloat = 7) -> some View {
        overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(.primary.opacity(0.14), lineWidth: 1) }
    }
}
