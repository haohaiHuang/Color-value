import Foundation

enum StudioColor {
    typealias RGB = ColorFormat.RGB

    struct OKLCH: Equatable {
        var lightness: Double
        var chroma: Double
        var hue: Double

        init(_ lightness: Double, _ chroma: Double, _ hue: Double) {
            self.lightness = lightness
            self.chroma = chroma
            self.hue = hue
        }

        init(_ rgb: RGB) {
            let value = ColorFormat.oklch(rgb)
            self.init(value.l, value.c < 0.0001 ? 0 : value.c, value.h)
        }

        func distanceSquared(to other: Self) -> Double {
            let lightnessDelta = lightness - other.lightness
            let hueDelta = (hue - other.hue) * .pi / 180
            let chromaDelta = chroma - other.chroma
            return lightnessDelta * lightnessDelta + chromaDelta * chromaDelta
                + 2 * chroma * other.chroma * (1 - cos(hueDelta))
        }
    }

    struct Mapping {
        let rgb: RGB
        let isInGamut: Bool
    }

    enum Input {
        case rgb(RGB)
        case oklch(OKLCH)

        var mapping: Mapping {
            switch self {
            case .rgb(let rgb): Mapping(rgb: rgb, isInGamut: true)
            case .oklch(let value): map(value)
            }
        }
    }

    static let maximumChroma = 0.4

    /// Uses the existing sRGB → OKLab transform in reverse. Compressing chroma
    /// keeps lightness and hue when a requested color falls outside sRGB.
    static func map(_ value: OKLCH) -> Mapping {
        let requested = linearSRGB(value)
        if requested.isInGamut {
            return Mapping(rgb: requested.rgb, isInGamut: true)
        }

        var neutral = OKLCH(value.lightness, 0, value.hue)
        var minChroma = 0.0
        var maxChroma = min(value.chroma, maximumChroma)
        for _ in 0..<16 {
            neutral.chroma = (minChroma + maxChroma) / 2
            if linearSRGB(neutral).isInGamut {
                minChroma = neutral.chroma
            } else {
                maxChroma = neutral.chroma
            }
        }
        neutral.chroma = minChroma
        return Mapping(rgb: linearSRGB(neutral).rgb, isInGamut: false)
    }

    static func parse(_ input: String) -> RGB? {
        parseInput(input)?.mapping.rgb
    }

    static func parseInput(_ input: String) -> Input? {
        var source = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if source.hasPrefix("--") {
            guard let colon = source.firstIndex(of: ":"),
                  isCustomPropertyName(source[..<colon])
            else { return nil }
            source = source[source.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
            if source.last == ";" { source.removeLast() }
            source = source.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if source.hasPrefix("var("), source.last == ")" {
            let body = source.dropFirst(4).dropLast()
            guard let comma = body.firstIndex(of: ","),
                  isCustomPropertyName(body[..<comma])
            else { return nil }
            source = body[body.index(after: comma)...].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let value = ColorFormat.parseHex(source) { return .rgb(value) }

        if let opening = source.firstIndex(of: "(") {
            guard source.last == ")" else { return nil }
            let name = String(source[..<opening])
            let body = source[source.index(after: opening)..<source.index(before: source.endIndex)]
            return parseFunction(name, body: body)
        }

        let tokens = source.split(whereSeparator: \.isWhitespace)
        guard let first = tokens.first else { return nil }
        if first == "rgb" || first == "hsl" {
            return parseFunction(String(first), body: source.dropFirst(first.count))
        }
        if source.contains("%"), let value = parseFunction("hsl", body: source[...]) { return value }
        return parseFunction("rgb", body: source[...])
    }

    static func copyString(_ key: String, _ rgb: RGB) -> String {
        switch key {
        case "oklch":
            let value = OKLCH(rgb)
            return String(format: "oklch(%.4f%% %.6f %.4f)", value.lightness * 100, value.chroma, value.hue)
        case "hsl":
            let r = Double(rgb.r) / 255
            let g = Double(rgb.g) / 255
            let b = Double(rgb.b) / 255
            let high = max(r, g, b)
            let low = min(r, g, b)
            let lightness = (high + low) / 2
            let delta = high - low
            let saturation = delta == 0 ? 0 : delta / (1 - abs(2 * lightness - 1))
            return String(format: "hsl(%.4f, %.4f%%, %.4f%%)", ColorFormat.hsv(rgb).hue,
                          saturation * 100, lightness * 100)
        default:
            return ColorFormat.copyString(key, rgb)
        }
    }

    private static func isCustomPropertyName(_ text: Substring) -> Bool {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.hasPrefix("--") && name.count > 2
            && name.dropFirst(2).allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }

    private static func parseFunction(_ name: String, body: Substring) -> Input? {
        let pieces = body.split(separator: "/", omittingEmptySubsequences: false)
        guard let channels = pieces.first, pieces.count <= 2 else { return nil }
        var tokens: [Substring]
        if channels.contains(",") || channels.contains("，") {
            guard name == "rgb" || name == "rgba" || name == "hsl" || name == "hsla",
                  pieces.count == 1 else { return nil }
            tokens = channels.split(omittingEmptySubsequences: false) { $0 == "," || $0 == "，" }
                .map { Substring($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            if tokens.count == 4 {
                guard let alpha = tokens.popLast(), opaque(alpha) else { return nil }
            }
        } else {
            tokens = channels.split(whereSeparator: \.isWhitespace)
            if pieces.count == 2 {
                let alpha = pieces[1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard opaque(alpha[...]) else { return nil }
            }
        }

        if name == "color" {
            guard tokens.count == 4, tokens[0] == "display-p3" else { return nil }
            let values = tokens.dropFirst().compactMap { unit($0, range: 0...1) }
            guard values.count == 3 else { return nil }
            return .rgb(displayP3(red: values[0], green: values[1], blue: values[2]))
        }

        guard tokens.count == 3 else { return nil }
        switch name {
        case "rgb", "rgba":
            let values = tokens.compactMap { unit($0, range: 0...255) }
            guard values.count == 3 else { return nil }
            return .rgb(RGB(Int(values[0].rounded()), Int(values[1].rounded()), Int(values[2].rounded())))
        case "hsl", "hsla":
            guard let hue = degrees(tokens[0]),
                  let saturation = unit(tokens[1], range: 0...100),
                  let lightness = unit(tokens[2], range: 0...100)
            else { return nil }
            return .rgb(hsl(hue: hue, saturation: saturation / 100, lightness: lightness / 100))
        case "oklch":
            guard let lightness = unit(tokens[0], range: 0...1),
                  let chroma = number(tokens[1].hasSuffix("%") ? tokens[1].dropLast() : tokens[1]),
                  chroma >= 0, let hue = degrees(tokens[2])
            else { return nil }
            let scale = tokens[1].hasSuffix("%") ? maximumChroma / 100 : 1
            return .oklch(OKLCH(lightness, min(chroma * scale, maximumChroma), hue))
        default:
            return nil
        }
    }

    static func number(_ text: Substring) -> Double? {
        guard text.allSatisfy({ "0123456789.eE+-".contains($0) }),
              let value = Double(text), value.isFinite else { return nil }
        return value
    }

    private static func unit(_ text: Substring, range: ClosedRange<Double>) -> Double? {
        if text.hasSuffix("%") {
            guard let value = number(text.dropLast()), (0...100).contains(value) else { return nil }
            return value / 100 * range.upperBound
        }
        guard let value = number(text), range.contains(value) else { return nil }
        return value
    }

    private static func opaque(_ text: Substring) -> Bool {
        unit(text, range: 0...1) == 1
    }

    private static func degrees(_ text: Substring) -> Double? {
        let units: [(String, Double)] = [("grad", 400), ("turn", 1), ("deg", 360), ("rad", 2 * .pi)]
        for (suffix, revolution) in units where text.hasSuffix(suffix) {
            return number(text.dropLast(suffix.count)).map { wrappedHue($0, revolution: revolution) }
        }
        return number(text).map { wrappedHue($0, revolution: 360) }
    }

    private static func wrappedHue(_ angle: Double, revolution: Double) -> Double {
        let remainder = angle.truncatingRemainder(dividingBy: revolution)
        return (remainder < 0 ? remainder + revolution : remainder) / revolution * 360
    }

    private static func hsl(hue: Double, saturation: Double, lightness: Double) -> RGB {
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let sector = hue / 60
        let x = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let shift = lightness - chroma / 2
        let channels: (Double, Double, Double)
        switch sector {
        case ..<1: channels = (chroma, x, 0)
        case ..<2: channels = (x, chroma, 0)
        case ..<3: channels = (0, chroma, x)
        case ..<4: channels = (0, x, chroma)
        case ..<5: channels = (x, 0, chroma)
        default: channels = (chroma, 0, x)
        }
        return RGB(
            Int(((channels.0 + shift) * 255).rounded()),
            Int(((channels.1 + shift) * 255).rounded()),
            Int(((channels.2 + shift) * 255).rounded())
        )
    }

    private struct LinearRGB {
        let red: Double
        let green: Double
        let blue: Double

        var isInGamut: Bool {
            // The rounded OKLab matrices leave sub-micro-unit error at sRGB primaries.
            let allowed = -0.000001...1.000001
            return allowed.contains(red) && allowed.contains(green) && allowed.contains(blue)
        }

        var rgb: RGB {
            func channel(_ linear: Double) -> Int {
                let unit = max(0, min(1, linear))
                let encoded = unit <= 0.0031308 ? 12.92 * unit : 1.055 * pow(unit, 1 / 2.4) - 0.055
                return Int((encoded * 255).rounded())
            }
            return RGB(channel(red), channel(green), channel(blue))
        }
    }

    private static func linearSRGB(_ value: OKLCH) -> LinearRGB {
        let angle = value.hue * .pi / 180
        let a = value.chroma * cos(angle)
        let b = value.chroma * sin(angle)
        let lRoot = value.lightness + 0.3963377774 * a + 0.2158037573 * b
        let mRoot = value.lightness - 0.1055613458 * a - 0.0638541728 * b
        let sRoot = value.lightness - 0.0894841775 * a - 1.2914855480 * b
        let l = lRoot * lRoot * lRoot
        let m = mRoot * mRoot * mRoot
        let s = sRoot * sRoot * sRoot
        return LinearRGB(
            red: 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            green: -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            blue: -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s
        )
    }

    private static func displayP3(red: Double, green: Double, blue: Double) -> RGB {
        func linearize(_ unit: Double) -> Double {
            unit <= 0.04045 ? unit / 12.92 : pow((unit + 0.055) / 1.055, 2.4)
        }
        let r = linearize(red)
        let g = linearize(green)
        let b = linearize(blue)
        return LinearRGB(
            red: 1.2249401763 * r - 0.2249401763 * g,
            green: -0.0420569547 * r + 1.0420569547 * g,
            blue: -0.0196375546 * r - 0.0786360456 * g + 1.0982736002 * b
        ).rgb
    }
}

struct StudioContrastPair: Equatable {
    var foreground: ColorFormat.RGB
    var background: ColorFormat.RGB

    var ratio: Double { Contrast.ratio(foreground, background) }
}

enum StudioContrastRepair {
    enum Adjustment: CaseIterable, Hashable {
        case foreground, background, both
    }

    enum Result: Equatable {
        case passes
        case suggestion(StudioContrastPair)
        case unavailable
    }

    /// Samples each adjustable hue's lightness path, including the unchanged
    /// color and both extremes. Every candidate is quantized before testing WCAG.
    static func suggest(_ pair: StudioContrastPair, target: Double, adjusting: Adjustment) -> Result {
        guard target.isFinite, (1...21).contains(target) else { return .unavailable }
        if pair.ratio >= target { return .passes }

        let foreground = candidates(for: pair.foreground, locked: adjusting == .background)
        let background = candidates(for: pair.background, locked: adjusting == .foreground)

        let darkerForeground = closest(dark: foreground, light: background, target: target)
        let darkerBackground = closest(dark: background, light: foreground, target: target)
        if let first = darkerForeground, darkerBackground.map({ first.cost <= $0.cost }) ?? true {
            return .suggestion(StudioContrastPair(foreground: first.dark.rgb, background: first.light.rgb))
        }
        if let second = darkerBackground {
            return .suggestion(StudioContrastPair(foreground: second.light.rgb, background: second.dark.rgb))
        }
        return .unavailable
    }

    private struct Candidate {
        let rgb: ColorFormat.RGB
        let luminance: Double
        let cost: Double

        init(rgb: ColorFormat.RGB, original: StudioColor.OKLCH) {
            self.rgb = rgb
            luminance = Contrast.relativeLuminance(rgb)
            cost = original.distanceSquared(to: StudioColor.OKLCH(rgb))
        }
    }

    private static func candidates(for color: ColorFormat.RGB, locked: Bool) -> [Candidate] {
        let original = StudioColor.OKLCH(color)
        var result = [Candidate(rgb: color, original: original)]
        guard !locked else { return result }

        var sampled = original
        var seen: Set<ColorFormat.RGB> = [color]
        for step in 0...512 {
            sampled.lightness = Double(step) / 512
            let rgb = StudioColor.map(sampled).rgb
            if seen.insert(rgb).inserted {
                result.append(Candidate(rgb: rgb, original: original))
            }
        }
        return result.sorted { $0.luminance < $1.luminance }
    }

    private struct Match {
        let dark: Candidate
        let light: Candidate
        var cost: Double { dark.cost + light.cost }
    }

    /// As the lighter luminance increases, eligible darker colors form
    /// a growing prefix. Keep its lowest-cost candidate for each lighter color.
    private static func closest(dark: [Candidate], light: [Candidate], target: Double) -> Match? {
        var best: Match?
        var bestDark: Candidate?
        var next = 0
        for lighter in light {
            while next < dark.count,
                  (lighter.luminance + 0.05) / (dark[next].luminance + 0.05) >= target {
                let candidate = dark[next]
                if bestDark.map({ candidate.cost < $0.cost }) ?? true { bestDark = candidate }
                next += 1
            }
            if let bestDark {
                let match = Match(dark: bestDark, light: lighter)
                if best.map({ match.cost < $0.cost }) ?? true { best = match }
            }
        }
        return best
    }
}

enum StudioTuning {
    struct Comparison: Equatable {
        let background: ColorFormat.RGB
        let target: Double
        let ratio: Double
    }

    struct Proposal: Equatable {
        let value: StudioColor.OKLCH
        let color: ColorFormat.RGB
        let comparison: Comparison?
    }

    enum Result: Equatable {
        case empty
        case unknown
        case conflicting
        case needsBackground
        case unavailable
        case proposal(Proposal)
    }

    private enum Meaning: CaseIterable, Hashable {
        case softer, darker, brighter, vivid, warmer, cooler, white, black, body, aa, aaa

        var phrases: [String] {
            switch self {
            case .softer: ["降低饱和度", "降低色度", "更柔和", "柔和", "清淡", "淡雅",
                           "less saturated", "softer", "soften", "muted", "mute", "soft"]
            case .darker: ["降低明度", "调暗", "加深", "压暗", "变深", "更深", "变暗", "更暗", "深一点", "暗一点",
                            "darker", "darken", "deepen", "less lightness"]
            case .brighter: ["提高明度", "提亮", "调亮", "变亮", "更亮", "亮一点", "浅一点", "变浅", "更浅",
                              "brighter", "brighten", "lighter", "lighten", "more lightness"]
            case .vivid: ["增加饱和度", "提高饱和度", "提高色度", "更饱和", "高饱和", "鲜艳",
                           "more saturated", "vivid", "vibrant", "saturate"]
            case .warmer: ["偏暖", "暖色调", "暖色", "温暖", "暖调", "暖", "warmer", "warm"]
            case .cooler: ["偏冷", "冷色调", "冷色", "清冷", "冷调", "冷", "cooler", "cool"]
            case .white: ["白色背景", "纯白背景", "白背景", "白底",
                           "white background", "white bg", "on white"]
            case .black: ["黑色背景", "纯黑背景", "黑背景", "黑底",
                           "black background", "black bg", "on black"]
            case .body: ["正文文字", "正常字号", "正文", "普通文本", "body text", "normal text", "body"]
            case .aa: ["aa"]
            case .aaa: ["aaa"]
            }
        }
    }

    private static let patterns = Meaning.allCases.map { ($0, pattern(for: $0.phrases)) }
    private static let opposites: [(Meaning, Meaning)] = [
        (.softer, .vivid), (.darker, .brighter), (.warmer, .cooler), (.white, .black),
    ]
    private static let filler = pattern(for: [
        "请把颜色", "请让颜色", "把当前颜色", "将当前颜色", "当前颜色", "颜色", "色调",
        "适合", "适用于", "用于", "好读", "可读", "达到", "通过", "满足", "级别", "一点点",
        "一点", "一些", "并且", "而且", "同时", "稍微", "略微", "调得", "调成", "改成", "调整", "做成",
        "请", "的", "更", "在", "上", "和", "级",
        "make it", "make the color", "make this color", "the current color", "a little",
        "a bit", "suitable for", "fit for", "works on", "with", "on", "for", "and", "please",
        "slightly", "more", "color", "colour", "tone", "wcag", "readable", "meet", "pass", "level",
    ])

    static func preview(_ text: String, from original: StudioColor.OKLCH) -> Result {
        var remaining = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !remaining.isEmpty else { return .empty }
        var meanings = Set<Meaning>()
        for (meaning, pattern) in patterns {
            let stripped = remove(pattern, from: remaining)
            if stripped != remaining {
                remaining = stripped
                meanings.insert(meaning)
            }
        }
        let unexplained = remove(filler, from: remaining)
        let separators: Set<Character> = [",", "，", "、", ".", "。", "!", "！", "?", "？", ";", "；", "+", ":", "：", "(", ")", "（", "）"]
        guard !meanings.isEmpty, unexplained.allSatisfy({ $0.isWhitespace || separators.contains($0) }) else {
            return .unknown
        }
        for (first, second) in opposites {
            if meanings.contains(first) && meanings.contains(second) { return .conflicting }
        }

        var value = original
        if meanings.contains(.warmer) { moveHue(of: &value, toward: 55) }
        if meanings.contains(.cooler) { moveHue(of: &value, toward: 245) }
        if meanings.contains(.darker) { value.lightness = max(0, value.lightness - 0.10) }
        if meanings.contains(.brighter) { value.lightness = min(1, value.lightness + 0.10) }
        if meanings.contains(.softer) { value.chroma *= 0.65 }
        if meanings.contains(.vivid), value.chroma > 0 {
            value.chroma = min(StudioColor.maximumChroma, value.chroma + 0.045)
        }

        let color = StudioColor.map(value).rgb
        guard meanings.contains(.white) || meanings.contains(.black) else {
            if !meanings.isDisjoint(with: [.body, .aa, .aaa]) { return .needsBackground }
            return .proposal(Proposal(value: value, color: color, comparison: nil))
        }

        let background = meanings.contains(.white) ? ColorFormat.RGB(255, 255, 255) : ColorFormat.RGB(0, 0, 0)
        let target = meanings.contains(.aaa) ? Contrast.normalAAA : Contrast.normalAA
        let pair = StudioContrastPair(foreground: color, background: background)
        let adjusted: ColorFormat.RGB
        switch StudioContrastRepair.suggest(pair, target: target, adjusting: .foreground) {
        case .passes:
            adjusted = color
        case .suggestion(let pair):
            adjusted = pair.foreground
            value = StudioColor.OKLCH(adjusted)
        case .unavailable:
            return .unavailable
        }
        let comparison = Comparison(background: background, target: target, ratio: Contrast.ratio(adjusted, background))
        return .proposal(Proposal(value: value, color: adjusted, comparison: comparison))
    }

    private static func pattern(for phrases: [String]) -> NSRegularExpression {
        let alternatives = phrases.sorted { $0.count > $1.count }.map { phrase in
            let escaped = NSRegularExpression.escapedPattern(for: phrase)
            return phrase.first?.isASCII == true ? "(?<![a-z])\(escaped)(?![a-z])" : escaped
        }
        // All user input is matched against escaped, built-in phrases.
        return try! NSRegularExpression(pattern: alternatives.joined(separator: "|"))
    }

    private static func remove(_ pattern: NSRegularExpression, from text: String) -> String {
        pattern.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
    }

    private static func moveHue(of color: inout StudioColor.OKLCH, toward target: Double) {
        if color.chroma < 0.0001 {
            color.hue = target
            color.chroma = 0.035
        } else {
            let distance = (target - color.hue + 540).truncatingRemainder(dividingBy: 360) - 180
            color.hue = (color.hue + distance * 0.35 + 360).truncatingRemainder(dividingBy: 360)
        }
    }
}
