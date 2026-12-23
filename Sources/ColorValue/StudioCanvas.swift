import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct StudioCanvas: View {
    @ObservedObject var image: StudioImage
    @ObservedObject var desk: DeskSession
    let onCompare: (ColorFormat.RGB, ColorFormat.RGB) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @GestureState private var dragSelection: CGRect?
    @State private var rendered: RenderedPreview?
    @State private var textAudit: CompletedAudit?
    @State private var auditAttempt = 0
    @State private var notice: String?

    private struct Request: Equatable {
        let documentID: UUID
        let region: StudioRaster.Region
        let target: ColorFormat.RGB
        let replacement: ColorFormat.RGB
    }

    private struct RenderedPreview {
        let request: Request
        let result: StudioRaster.Recolor?
    }

    private struct AuditRequest: Equatable {
        let documentID: UUID
        let attempt: Int
    }

    private struct CompletedAudit {
        let request: AuditRequest
        let report: StudioRaster.TextAudit?
    }

    private var auditRequest: AuditRequest? {
        guard image.edit.mode == .textAudit, !image.loading, let document = image.document else { return nil }
        return AuditRequest(documentID: document.id, attempt: auditAttempt)
    }

    private var activeAudit: CompletedAudit? {
        guard let auditRequest, textAudit?.request == auditRequest else { return nil }
        return textAudit
    }

    private var auditWarnings: [StudioRaster.TextContrast] {
        activeAudit?.report?.estimates.filter(\.needsReview) ?? []
    }

    private var replacement: ColorFormat.RGB? {
        guard let board = desk.board, board.document.id == image.document?.id else { return nil }
        return board.palette[desk.selected]
    }

    private var request: Request? {
        guard image.edit.mode == .recolor, !image.loading, let replacement, let document = image.document,
              desk.board?.document.id == document.id,
              let selection = image.edit.selection, let target = image.edit.target,
              let region = document.raster.region(for: selection)
        else { return nil }
        return Request(documentID: document.id, region: region, target: target, replacement: replacement)
    }

    private var currentResult: StudioRaster.Recolor? {
        guard let request, rendered?.request == request else { return nil }
        return rendered?.result
    }

    private var pendingPreview: Bool {
        guard let request else { return false }
        return rendered?.request != request
    }

    private var contrastResult: Contrast.Result? {
        guard let result = currentResult, result.matchedPixels > 0, let companion = result.companion,
              let request
        else { return nil }
        return Contrast.evaluate(fg: image.edit.showOriginal ? request.target : request.replacement, bg: companion)
    }

    var body: some View {
        let request = request
        let auditRequest = auditRequest
        VStack(alignment: .leading, spacing: 8) {
            toolbar
            if let document = image.document {
                if image.edit.mode == .textAudit {
                    auditSummary
                } else {
                    Text(hint)
                        .font(StudioStyle.heading)
                        .foregroundStyle(StudioStyle.ink)
                        .lineLimit(2, reservesSpace: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .help(hint)
                }
                artboard(document)
                if image.edit.mode == .textAudit {
                    Text(studioText(
                        "本机估算，仅本次会话保留。点击标记复核，正文 AA ≥ 4.5:1。",
                        "Estimates stay on this device for this session. Select a mark to verify colors. Body AA ≥ 4.5:1."
                    ))
                    .font(StudioStyle.note)
                    .foregroundStyle(StudioStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    colorMapping
                    recolorActions(document)
                }
            } else {
                emptyArtboard
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { useRecolorMode() }
        .onChange(of: image.document?.id) {
            rendered = nil
            textAudit = nil
            notice = nil
            useRecolorMode()
        }
        .onChange(of: image.loading) { _, loading in
            if loading { notice = nil }
        }
        .onChange(of: replacement) {
            if image.edit.mode == .recolor, image.edit.selection != nil {
                image.edit.showOriginal = false
            }
            notice = nil
        }
        .task(id: request) {
            guard let request, let document = image.document, request.documentID == document.id,
                  rendered?.request != request else { return }
            let result = await document.raster.recolor(
                region: request.region, target: request.target, replacement: request.replacement
            )
            guard !Task.isCancelled, self.request == request else { return }
            rendered = RenderedPreview(request: request, result: result)
        }
        .task(id: auditRequest) {
            guard let auditRequest, let document = image.document, auditRequest.documentID == document.id,
                  textAudit?.request != auditRequest else { return }
            let report = try? await document.raster.auditText()
            guard !Task.isCancelled, self.auditRequest == auditRequest else { return }
            textAudit = CompletedAudit(request: auditRequest, report: report)
        }
    }

    private func useRecolorMode() {
        if image.edit.mode == .sample { image.edit.mode = .recolor }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Picker(studioText("画布工具", "Canvas tool"), selection: $image.edit.mode) {
                Text(studioText("局部换色", "Recolor")).tag(StudioImage.Edit.Mode.recolor)
                Text(studioText("文字检查", "Text Check")).tag(StudioImage.Edit.Mode.textAudit)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
            .disabled(image.document == nil || image.loading)
            Spacer(minLength: 0)
            if image.edit.mode == .recolor,
               let contrastResult, let request, let companion = currentResult?.companion {
                Button {
                    onCompare(image.edit.showOriginal ? request.target : request.replacement, companion)
                } label: {
                    Label(studioText("选区对比 ", "Selection ") + Contrast.ratioText(contrastResult),
                          systemImage: contrastResult.normalAA ? "checkmark.circle" : "exclamationmark.circle")
                        .monospacedDigit()
                }
                .buttonStyle(StudioButtonStyle())
                .help(studioText(
                    "与框内其它主色 \(ColorFormat.hexString(companion)) 的对比度，点击检查。",
                    "Contrast against \(ColorFormat.hexString(companion)), the dominant other color. Click to check."
                ))
                .accessibilityLabel(studioText(
                    "检查选区对比度 \(Contrast.ratioText(contrastResult))",
                    "Check selection contrast \(Contrast.ratioText(contrastResult))"
                ))
                .accessibilityValue(contrastResult.normalAA
                    ? studioText("正文 AA 通过", "Body AA passes")
                    : studioText("正文 AA 未通过", "Body AA fails"))
            }
        }
        .frame(minHeight: StudioStyle.control)
    }

    private var emptyArtboard: some View {
        ZStack {
            boardBackground
            VStack(spacing: 8) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(StudioStyle.muted)
                    .accessibilityHidden(true)
                Text(studioText("请先在左侧导入图片", "Import an image on the left"))
                    .font(StudioStyle.body)
                    .foregroundStyle(StudioStyle.muted)
                    .multilineTextAlignment(.center)
            }
            .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { progress }
    }

    private var boardBackground: some View {
        RoundedRectangle(cornerRadius: StudioStyle.radius)
            .fill(StudioStyle.raised)
    }

    private func artboard(_ document: StudioImageDocument) -> some View {
        ZStack {
            boardBackground
            GeometryReader { geometry in
                let available = CGSize(width: geometry.size.width - 8, height: geometry.size.height - 8)
                if available.width > 0, available.height > 0 {
                    let scale = min(
                        available.width / CGFloat(document.raster.width),
                        available.height / CGFloat(document.raster.height)
                    )
                    let size = CGSize(
                        width: CGFloat(document.raster.width) * scale,
                        height: CGFloat(document.raster.height) * scale
                    )
                    photo(document, size: size)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }
            }
        }
        .frame(minHeight: 110, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { progress }
    }

    @ViewBuilder
    private var progress: some View {
        if image.loading || pendingPreview || (auditRequest != nil && activeAudit == nil) {
            ProgressView()
                .controlSize(.small)
                .padding(8)
                .background(.regularMaterial, in: Capsule())
                .padding(10)
                .accessibilityLabel(progressLabel)
        }
    }

    private var progressLabel: String {
        if image.loading { return studioText("正在载入", "Importing") }
        if auditRequest != nil { return studioText("正在识别文字", "Recognizing text") }
        return studioText("正在渲染", "Rendering")
    }

    private func photo(_ document: StudioImageDocument, size: CGSize) -> some View {
        let displayed = if image.edit.showOriginal {
            document.raster.image
        } else if let request, let rendered,
                  rendered.request.documentID == request.documentID,
                  rendered.request.region == request.region, rendered.request.target == request.target,
                  let result = rendered.result {
            result.image
        } else {
            document.raster.image
        }
        return ZStack(alignment: .topLeading) {
            checkerboard
            Image(decorative: displayed, scale: 1)
                .resizable()
                .interpolation(.high)
            if image.edit.mode == .recolor, let rect = dragSelection ?? image.edit.selection {
                selectionMark(rect, size: size)
                    .allowsHitTesting(false)
            }
            if image.edit.mode == .textAudit {
                ForEach(auditWarnings) { warning in
                    textAuditMark(warning, size: size)
                }
            } else if let point = image.edit.sampledPoint {
                Image(systemName: "scope")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 1)
                    .shadow(color: .black, radius: 1)
                    .position(x: point.x * size.width, y: point.y * size.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($dragSelection) { gesture, rect, _ in
                    if image.edit.mode == .recolor, isDrag(gesture) {
                        rect = selectionRect(gesture, size: size)
                    }
                }
                .onEnded { gesture in
                    guard image.edit.mode == .recolor, !image.loading, image.document?.id == document.id else { return }
                    if isDrag(gesture) {
                        let rect = selectionRect(gesture, size: size)
                        guard !rect.isEmpty else {
                            notice = studioText("请拖出一个矩形区域。", "Drag to select a rectangular area.")
                            return
                        }
                        notice = nil
                        var edit = image.edit
                        edit.selection = rect
                        edit.target = Self.sourceColor(
                            in: document.raster, selection: rect, sampledPoint: edit.sampledPoint
                        )
                        edit.showOriginal = false
                        image.edit = edit
                        return
                    }
                    let point = normalized(gesture.location, size: size)
                    guard let color = document.raster.sample(at: point) else {
                        notice = studioText("这里是透明像素，请点击有颜色的位置。", "This pixel is transparent. Click a colored area.")
                        return
                    }
                    notice = nil
                    var edit = image.edit
                    edit.sampledPoint = point
                    edit.target = color
                    edit.showOriginal = false
                    image.edit = edit
                },
            including: image.edit.mode == .recolor && !image.loading ? .all : .subviews
        )
        .accessibilityLabel(document.name)
        .accessibilityHint(image.edit.mode == .textAudit
            ? studioText("点标记复核文字与背景色。", "Select a mark to verify its text and background colors.")
            : hint)
        .help(image.edit.mode == .textAudit
            ? studioText("点标记复核文字与背景色。", "Select a mark to verify its text and background colors.")
            : studioText("拖框替换主色，或先点选原色再框选。", "Drag to recolor the dominant color, or click a source color first."))
    }

    private func textAuditMark(_ warning: StudioRaster.TextContrast, size: CGSize) -> some View {
        let frame = warning.frame
        let ratio = Contrast.ratioText(warning.result)
        let title = studioText("复核文字对比度 \(ratio)", "Verify text contrast \(ratio)")
        return Button {
            onCompare(warning.foreground, warning.background)
        } label: {
            Rectangle()
                .fill(.orange.opacity(0.15))
                .strokeBorder(.black.opacity(0.75), lineWidth: 3)
                .overlay { Rectangle().strokeBorder(.orange, lineWidth: 1.5) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(width: max(12, frame.width * size.width + 4), height: max(12, frame.height * size.height + 4))
        .help(title)
        .accessibilityLabel(title)
        .position(x: frame.midX * size.width, y: frame.midY * size.height)
    }

    private var checkerboard: some View {
        Canvas { context, size in
            let step = 10.0
            let rows = Int((size.height / step).rounded(.up))
            let columns = Int((size.width / step).rounded(.up))
            var squares = Path()
            for row in 0..<rows {
                for column in stride(from: row % 2, to: columns, by: 2) {
                    squares.addRect(CGRect(x: Double(column) * step, y: Double(row) * step, width: step, height: step))
                }
            }
            context.fill(squares, with: .color(.primary.opacity(0.13)))
        }
        .background(colorScheme == .dark ? Color(white: 0.23) : Color(white: 0.94))
        .accessibilityHidden(true)
    }

    private func selectionMark(_ rect: CGRect, size: CGSize) -> some View {
        let width = rect.width * size.width
        let height = rect.height * size.height
        return Rectangle()
            .strokeBorder(.black.opacity(0.65), lineWidth: 3)
            .overlay { Rectangle().strokeBorder(.white, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
            .frame(width: width, height: height)
            .position(x: rect.midX * size.width, y: rect.midY * size.height)
    }

    private var auditSummary: some View {
        HStack(spacing: 8) {
            Text(auditStatus)
                .font(StudioStyle.heading)
                .foregroundStyle(StudioStyle.ink)
                .lineLimit(2)
            Spacer(minLength: 0)
            if let activeAudit, activeAudit.report == nil {
                Button(studioText("重试", "Retry")) { auditAttempt += 1 }
                    .buttonStyle(StudioButtonStyle())
            }
        }
    }

    private var auditStatus: String {
        guard let activeAudit else { return studioText("正在识别文字并估算对比度…", "Recognizing text and estimating contrast…") }
        guard let report = activeAudit.report else { return studioText("文字识别失败。", "Text recognition failed.") }
        if report.recognizedCount == 0 { return studioText("未识别到文字。", "No text recognized.") }
        let estimated = report.estimates.count
        if estimated == 0 { return studioText("识别到文字，但无法估算颜色。", "Text found, but color estimates were unavailable.") }
        let count = auditWarnings.count
        return studioText(
            "已估算 \(estimated)/\(report.recognizedCount) 处 · \(count) 处疑似低于正文 AA",
            "Estimated \(estimated)/\(report.recognizedCount) areas · \(count) possibly below body AA"
        )
    }

    private var colorMapping: some View {
        HStack(spacing: 12) {
            colorLabel(studioText("源色", "Source"), image.edit.target,
                       placeholder: studioText("框选取色", "Auto from area"))
            Image(systemName: "arrow.right")
                .font(StudioStyle.label)
                .foregroundStyle(StudioStyle.muted)
                .accessibilityHidden(true)
            colorLabel(studioText("换为 · ", "Use ") + DeskPalette.role(desk.selected), replacement,
                       placeholder: studioText("载入中", "Loading"))
            Spacer(minLength: 0)
            Button(studioText("重选", "Reset")) {
                var edit = image.edit
                edit.selection = nil
                edit.sampledPoint = nil
                edit.target = nil
                edit.showOriginal = false
                image.edit = edit
                notice = nil
            }
            .buttonStyle(StudioButtonStyle())
            .help(studioText("清除源色与选区", "Clear the source color and selection"))
            .disabled(image.loading || (image.edit.selection == nil && image.edit.target == nil))
        }
    }

    private func recolorActions(_ document: StudioImageDocument) -> some View {
        HStack(spacing: 8) {
            Picker(studioText("画面版本", "Image version"), selection: $image.edit.showOriginal) {
                Text(studioText("原图", "Original")).tag(true)
                Text(studioText("效果", "Effect")).tag(false)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
            .disabled(!hasPreview)
            Spacer(minLength: 0)
            if let onOverlay = image.onOverlay {
                Button(studioText("原位预览", "In place")) {
                    guard let result = currentResult else { return }
                    onOverlay(NSImage(cgImage: result.image, size: .zero))
                }
                .buttonStyle(StudioButtonStyle())
                .disabled(!hasPreview)
            }
            Button(studioText("另存 PNG…", "Save PNG…")) {
                guard let result = currentResult else { return }
                export(result.image, document: document)
            }
            .buttonStyle(StudioButtonStyle(primary: true))
            .disabled(!hasPreview)
        }
    }

    private var hint: String {
        if let notice { return notice }
        if image.loading { return studioText("正在载入图片…", "Loading the image…") }
        if replacement == nil { return studioText("正在准备换色…", "Preparing the replacement color…") }
        if image.edit.selection == nil {
            if image.edit.target != nil {
                return studioText("拖框确定区域，替换已点选的颜色。", "Drag over the area to replace your sampled color.")
            }
            if image.document?.sourceURL == DeskAsset.url("Courtyard"), desk.selected != 3 {
                return studioText("框住照片里的门，再点下方的「辅助色」。", "Drag over the door, then choose Accent below.")
            }
            return studioText("框住想换色的部分，再点下方色块。", "Drag over an area, then choose a swatch below.")
        }
        if image.edit.target == nil {
            return studioText("框内没有可换的颜色，请重新框选。", "Select an area containing visible colors.")
        }
        if pendingPreview { return studioText("正在呈现换色效果…", "Rendering the new color…") }
        if let currentResult, currentResult.matchedPixels == 0 {
            return studioText("框内没有匹配色，点击框内颜色再试。", "No match in this area. Click a source color inside it.")
        }
        if let request, rendered?.request == request, rendered?.result == nil {
            return studioText("无法生成预览，请重新框选。", "Couldn’t render the preview. Select an area again.")
        }
        if image.edit.showOriginal {
            return studioText("正在查看原图，切换「效果」查看换色。", "Viewing the original. Switch to Effect to see the new color.")
        }
        if let target = image.edit.target, let replacement,
           StudioColor.OKLCH(target).distanceSquared(to: StudioColor.OKLCH(replacement)) < 0.05 * 0.05 {
            return studioText("新旧颜色接近，点下方其他色块看差别。", "The colors look similar. Try another swatch below.")
        }
        return studioText("下方选色或右侧调色，满意后另存效果。", "Choose a swatch or adjust the color on the right, then save.")
    }

    private var hasPreview: Bool {
        !image.loading && (currentResult?.matchedPixels ?? 0) > 0
    }

    private func colorLabel(_ title: String, _ color: ColorFormat.RGB?, placeholder: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 5)
                .fill(color.map { Color($0) } ?? StudioStyle.raised)
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(StudioStyle.line) }
                .overlay {
                    if color == nil {
                        Image(systemName: "viewfinder")
                            .font(StudioStyle.note)
                            .foregroundStyle(StudioStyle.muted)
                    }
                }
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(StudioStyle.note)
                    .foregroundStyle(StudioStyle.muted)
                    .lineLimit(1)
                Text(color.map { ColorFormat.hexString($0) } ?? placeholder)
                    .font(color == nil ? StudioStyle.label : StudioStyle.number)
                    .foregroundStyle(StudioStyle.ink)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// A manually sampled point takes precedence; a direct drag samples only its selected region.
    nonisolated static func sourceColor(in raster: StudioRaster, selection: CGRect,
                                        sampledPoint: CGPoint? = nil) -> ColorFormat.RGB? {
        guard let region = raster.region(for: selection) else { return nil }
        if let sampledPoint, let color = raster.sample(at: sampledPoint) { return color }
        return raster.swatches(in: region).first?.color
    }

    private func isDrag(_ gesture: DragGesture.Value) -> Bool {
        hypot(gesture.translation.width, gesture.translation.height) > 4
    }

    private func selectionRect(_ gesture: DragGesture.Value, size: CGSize) -> CGRect {
        let start = normalized(gesture.startLocation, size: size)
        let end = normalized(gesture.location, size: size)
        return CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y),
            width: abs(end.x - start.x), height: abs(end.y - start.y)
        )
    }

    private func normalized(_ point: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: min(1, max(0, point.x / size.width)), y: min(1, max(0, point.y / size.height)))
    }

    private func export(_ bitmap: CGImage, document: StudioImageDocument) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let name = (document.name as NSString).deletingPathExtension
        panel.nameFieldStringValue = studioText("\(name)-试色.png", "\(name)-recolor.png")
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            if let original = document.sourceURL,
               url.standardizedFileURL.resolvingSymlinksInPath() == original.standardizedFileURL.resolvingSymlinksInPath() {
                notice = studioText("请选择不同的文件名以保留原图。", "Choose a different filename to keep the original.")
                return
            }
            Task {
                do {
                    try await StudioImageDocument.savePNG(bitmap, to: url)
                    notice = studioText("已导出 \(url.lastPathComponent)", "Exported \(url.lastPathComponent)")
                } catch {
                    notice = studioText("无法写入 PNG 文件。", "Couldn't write the PNG file.")
                }
            }
        }
    }
}
