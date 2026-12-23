import Foundation
import Testing
@testable import ColorValue

@Suite("Studio 桌面色卡")
struct StudioCardTests {
    private let white = ColorFormat.RGB(255, 255, 255)
    private let black = ColorFormat.RGB(0, 0, 0)
    private let origin = CGRect(x: 0, y: 0, width: 200, height: 120)

    @Test("边缘靠近或刚接触时出现对比，分开后清除")
    func nearThenSeparate() throws {
        let nearby = origin.offsetBy(dx: origin.width + 24, dy: 0)
        let pair = try #require(StudioCardComparison.closest(to: 0, among: [(white, origin), (black, nearby)]))
        #expect(pair.placement == .nearby)
        #expect(pair.foreground == black)
        #expect(pair.background == white)
        #expect(Contrast.ratioText(pair.result) == "21:1")
        #expect(pair.grade == .aaa)

        let touching = origin.offsetBy(dx: origin.width, dy: 0)
        #expect(StudioCardComparison.closest(to: 0, among: [(white, origin), (black, touching)])?.placement == .nearby)

        let separated = nearby.offsetBy(dx: 1, dy: 0)
        #expect(StudioCardComparison.closest(to: 0, among: [(white, origin), (black, separated)]) == nil)
        #expect(StudioCardComparison.closest(to: 0, among: [(white, origin)]) == nil)
    }

    @Test("重叠优先于接触，角对角按实际距离判断")
    func overlapsAndCorners() throws {
        let touching = origin.offsetBy(dx: origin.width, dy: 0)
        let overlapping = origin.offsetBy(dx: 195, dy: 100)
        let gray = ColorFormat.RGB(119, 119, 119)
        let pair = try #require(StudioCardComparison.closest(
            to: 0, among: [(white, origin), (black, touching), (gray, overlapping)]
        ))
        #expect(pair.placement == .overlapping)
        #expect(pair.foreground == gray)

        let nextToCorner = origin.offsetBy(dx: origin.width + 12, dy: origin.height + 12)
        #expect(StudioCardComparison.closest(to: 0, among: [(white, origin), (black, nextToCorner)])?.placement == .nearby)

        let awayFromCorner = origin.offsetBy(dx: origin.width + 20, dy: origin.height + 20)
        #expect(StudioCardComparison.closest(to: 0, among: [(white, origin), (black, awayFromCorner)]) == nil)
    }

    @Test("色卡对比复用实际 WCAG 结果与分级")
    func wcagGrades() throws {
        let cases: [(ColorFormat.RGB, String, StudioCardComparison.Grade)] = [
            (black, "21:1", .aaa),
            (ColorFormat.RGB(118, 118, 118), "4.54:1", .aa),
            (ColorFormat.RGB(119, 119, 119), "4.47:1", .largeAA),
            (white, "1:1", .fail)
        ]
        for (foreground, ratio, grade) in cases {
            let pair = try #require(StudioCardComparison.closest(to: 0, among: [(white, origin), (foreground, origin)]))
            #expect(pair.placement == .overlapping)
            #expect(pair.result == Contrast.evaluate(fg: foreground, bg: white))
            #expect(Contrast.ratioText(pair.result) == ratio)
            #expect(pair.grade == grade)
        }
    }
}
