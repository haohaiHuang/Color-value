import AppKit
import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import ColorValue

@Suite("Studio 图片分析和试色")
struct StudioImageTests {
    private let red = ColorFormat.RGB(255, 0, 0)
    private let green = ColorFormat.RGB(0, 255, 0)
    private let blue = ColorFormat.RGB(0, 0, 255)
    private let white = ColorFormat.RGB(255, 255, 255)

    @Test("纯色与分区图提取实际色值及占比")
    func swatches() throws {
        let solid = try raster(width: 2, height: 2, [red, red, red, red])
        #expect(solid.swatches().map(\.color) == [red])
        #expect(solid.swatches().map(\.share) == [1])

        let sections = try raster(width: 2, height: 2, [red, red, red, blue])
        #expect(sections.swatches().map(\.color) == [red, blue])
        #expect(sections.swatches().map(\.share) == [0.75, 0.25])
    }

    @Test("像素方向从左上开始，最右和最下边缘可采样")
    func sampleCoordinates() throws {
        let image = try raster(width: 2, height: 2, [red, green, blue, white])
        #expect(image.sample(at: CGPoint(x: 0, y: 0)) == red)
        #expect(image.sample(at: CGPoint(x: 1, y: 0)) == green)
        #expect(image.sample(at: CGPoint(x: 0, y: 1)) == blue)
        #expect(image.sample(at: CGPoint(x: 1, y: 1)) == white)
        #expect(image.sample(at: CGPoint(x: 0.499, y: 0.499)) == red)
        #expect(image.sample(at: CGPoint(x: 0.5, y: 0.5)) == white)
        #expect(image.sample(at: CGPoint(x: 1.001, y: 0)) == nil)
        #expect(image.sample(at: CGPoint(x: -0.001, y: 0)) == nil)
    }

    @Test("完全透明像素不参与取样或提取，半透明像素返回还原的 RGB")
    func alphaHandling() throws {
        let image = try raster(width: 3, height: 1, [red, green, blue], alpha: [0, 128, 255])
        #expect(image.sample(at: .zero) == nil)
        #expect(image.sample(at: CGPoint(x: 0.5, y: 0)) == green)
        #expect(image.swatches().map(\.color) == [blue, green])
    }

    @Test("仅修改框内目标及近似色，保留纹理差值、其它像素与源图")
    func localRecolor() async throws {
        let darkRed = ColorFormat.RGB(240, 0, 0)
        let original = try raster(
            width: 4, height: 2, [red, darkRed, blue, red, red, red, blue, red], alpha: [255, 255, 255, 255, 0, 255, 255, 255]
        )
        let region = try #require(original.region(for: CGRect(x: -0.25, y: 0, width: 1, height: 0.5)))
        #expect(region.columns == 0..<3)
        #expect(region.rows == 0..<1)

        let replacement = ColorFormat.RGB(20, 255, 0)
        let result = try #require(await original.recolor(region: region, target: red, replacement: replacement))
        let preview = try #require(StudioRaster(result.image))
        #expect(result.matchedPixels == 2)
        #expect(result.companion == blue)
        #expect(preview.sample(at: .zero) == replacement)
        #expect(preview.sample(at: CGPoint(x: 0.25, y: 0)) == ColorFormat.RGB(5, 255, 0))
        #expect(preview.sample(at: CGPoint(x: 0.5, y: 0)) == blue)
        #expect(preview.sample(at: CGPoint(x: 1, y: 0)) == red)
        #expect(preview.sample(at: CGPoint(x: 0, y: 1)) == nil)
        #expect(preview.sample(at: CGPoint(x: 0.25, y: 1)) == red)
        #expect(original.sample(at: .zero) == red)
        #expect(original.sample(at: CGPoint(x: 0.25, y: 0)) == darkRed)
    }

    @Test("PNG 副本像素尺寸和透明度不变，可读回替换色")
    func exportPNG() async throws {
        let original = try raster(width: 2, height: 1, [red, red], alpha: [128, 0])
        let region = try #require(original.region(for: CGRect(x: 0, y: 0, width: 1, height: 1)))
        let result = try #require(await original.recolor(region: region, target: red, replacement: blue))
        #expect(result.matchedPixels == 1)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        try await StudioImageDocument.savePNG(result.image, to: url)
        let exported = try #require(await StudioImageDocument.read(.file(url), name: "PNG"))
        #expect(exported.raster.width == 2)
        #expect(exported.raster.height == 1)
        #expect(exported.raster.sample(at: .zero) == blue)
        #expect(exported.raster.sample(at: CGPoint(x: 1, y: 0)) == nil)
        let visibleAlpha = try #require(exported.raster.image.dataProvider?.data as Data?)
        #expect(visibleAlpha[3] == 128)
        #expect(original.sample(at: .zero) == red)
    }

    @MainActor
    @Test("截图异步入载保留原位预览回调，打开其它图像时清除")
    func overlayLifetime() async throws {
        let fixture = try raster(width: 2, height: 1, [red, green])
        let screenshot = NSImage(cgImage: fixture.image, size: .zero)
        let studio = StudioImage()
        studio.load(screenshot, name: "Capture")
        var dismissed = false
        studio.onOverlay = { dismissed = $0 == nil }

        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(5)
        while studio.loading && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(studio.document?.name == "Capture")
        #expect(studio.onOverlay != nil)
        #expect(!dismissed)

        studio.load(screenshot, name: "Another image")
        #expect(studio.onOverlay == nil)
        #expect(dismissed)
    }

    @Test("文字框从 Vision 左下转换至画布左上，暗字亮底正确标记")
    func darkTextEstimate() throws {
        let text = ColorFormat.RGB(109, 109, 109)
        let background = ColorFormat.RGB(239, 239, 239)
        let image = try textFixture(foreground: text, background: background)
        let estimate = try #require(image.estimatedTextContrast(
            visionBox: CGRect(x: 0.25, y: 0.625, width: 0.5, height: 0.25)
        ))
        #expect(estimate.frame == CGRect(x: 0.25, y: 0.125, width: 0.5, height: 0.25))
        #expect(estimate.foreground == text)
        #expect(estimate.background == background)
        #expect(Contrast.ratio(text, background) < Contrast.normalAA)
        #expect(estimate.result.ratio == 4.49)
        #expect(estimate.needsReview)
    }

    @Test("亮字暗底按未截断比值通过正文 AA")
    func lightTextEstimate() throws {
        let text = ColorFormat.RGB(142, 142, 142)
        let background = ColorFormat.RGB(40, 40, 40)
        let image = try textFixture(foreground: text, background: background)
        let estimate = try #require(image.estimatedTextContrast(
            visionBox: CGRect(x: 0.25, y: 0.625, width: 0.5, height: 0.25)
        ))
        #expect(estimate.foreground == text)
        #expect(estimate.background == background)
        #expect(Contrast.ratio(text, background) > Contrast.normalAA)
        #expect(estimate.result.ratio == 4.5)
        #expect(!estimate.needsReview)
    }

    @Test("单色文字框没有可估算色对")
    func singleColorTextEstimate() throws {
        let image = try textFixture(foreground: white, background: white)
        #expect(image.estimatedTextContrast(
            visionBox: CGRect(x: 0.25, y: 0.625, width: 0.5, height: 0.25)
        ) == nil)
    }

    private func textFixture(foreground: ColorFormat.RGB, background: ColorFormat.RGB) throws -> StudioRaster {
        var colors = Array(repeating: background, count: 64)
        for index in [11, 12, 19, 20] { colors[index] = foreground }
        return try raster(width: 8, height: 8, colors)
    }

    private func raster(
        width: Int, height: Int, _ colors: [ColorFormat.RGB], alpha: [UInt8]? = nil
    ) throws -> StudioRaster {
        let rgba = colors.enumerated().flatMap { index, rgb -> [UInt8] in
            [UInt8(rgb.r), UInt8(rgb.g), UInt8(rgb.b), alpha?[index] ?? 255]
        }
        let provider = try #require(CGDataProvider(data: Data(rgba) as CFData))
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let image = try #require(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.union(
                CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
            ),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
        return try #require(StudioRaster(image))
    }
}
