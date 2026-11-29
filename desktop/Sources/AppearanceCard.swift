import AppKit
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

struct PetSharePortrait {
    var headwear: String?
    var eyewear: String?
    var eyewearSide: String?

    var hasHeadwear: Bool { headwear.map { $0 != "A00" } ?? false }
    var showsRightEye: Bool { eyewear == "A11" && eyewearSide == "left" }

    var suggestedTitle: String? {
        headwear == "A10" || eyewear == "A11" ? "今天出海" : nil
    }
}

struct PetAppearanceShareCard: Identifiable, Transferable {
    let id = UUID()
    let title: String
    let png: Data
    fileprivate let color: AppearanceCardPalette
    fileprivate let options: AppearanceCardOptions
    private let sprite: CGImage
    private let breed: String?
    private let coat: String?
    private let portrait: PetSharePortrait

    @MainActor
    static func make(sprite: NSImage, title: String, breed: String?, coat: String?,
                     pigments: [String], portrait: PetSharePortrait = .init()) -> Self? {
        guard let source = sprite.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let sprite = Self.croppedSprite(source) else { return nil }
        let themed = portrait.suggestedTitle != nil
        var options = AppearanceCardOptions()
        if themed { options.finish = .softDither }
        return Self(sprite: sprite, title: title, breed: breed, coat: coat, portrait: portrait,
                    color: themed ? .apricot : AppearanceCardPalette(pigments: pigments), options: options)
    }

    private static func croppedSprite(_ image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        guard let pixels = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let bytes = pixels.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        pixels.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var left = width
        var top = height
        var right = -1
        var bottom = -1
        for y in 0..<height {
            for x in 0..<width where bytes[(y * width + x) * 4 + 3] > 0 {
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
            }
        }
        guard right >= left else { return nil }
        return image.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1))
    }

    fileprivate var editableCopy: AppearanceCardCopy {
        options.copy ?? Self.defaultCopy(title: title, breed: breed, coat: coat, portrait: portrait)
    }

    private static func defaultCopy(title: String, breed: String?, coat: String?,
                                    portrait: PetSharePortrait) -> AppearanceCardCopy {
        let footer = [breed.map { "品种 " + $0 }, coat.map { "毛色 " + $0 }]
            .compactMap { $0 }.joined(separator: " · ")
        return .init(header: "陪你喵", title: portrait.suggestedTitle ?? title, footer: footer)
    }

    @MainActor
    fileprivate func recolored(_ color: AppearanceCardPalette) -> Self? {
        var options = options
        if options.finish == .silver { options.silverOriginal = false }
        return Self(sprite: sprite, title: title, breed: breed, coat: coat, portrait: portrait, color: color, options: options)
    }

    @MainActor
    fileprivate func adapting(_ update: (inout AppearanceCardOptions) -> Void) -> Self? {
        var options = options
        update(&options)
        return Self(sprite: sprite, title: title, breed: breed, coat: coat, portrait: portrait, color: color, options: options)
    }

    @MainActor
    private init?(sprite: CGImage, title: String, breed: String?, coat: String?,
                  portrait: PetSharePortrait, color: AppearanceCardPalette, options: AppearanceCardOptions) {
        let artwork: CGImage
        if options.finish == .original {
            artwork = sprite
        } else {
            guard let processed = PetCoverSprite.render(sprite, palette: color, options: options) else { return nil }
            artwork = processed
        }
        let copy = options.copy ?? Self.defaultCopy(title: title, breed: breed, coat: coat, portrait: portrait)
        let png: Data?
        switch options.composition {
        case .fullBody:
            png = Self.render(PetAppearanceArtwork(sprite: artwork, copy: copy, palette: color, options: options))
        case .halfFace:
            png = Self.render(PetHalfFaceArtwork(sprite: artwork, portrait: portrait, copy: copy, palette: color, options: options))
        case .fullFace:
            let cover = PetFullFaceArtwork(sprite: artwork, portrait: portrait, copy: copy, palette: color, options: options)
            guard let plate = Self.renderImage(cover.plate) else { return nil }
            png = Self.render(cover.captioned(plate))
        }
        guard let png else { return nil }
        self.sprite = sprite
        self.title = title
        self.breed = breed
        self.coat = coat
        self.portrait = portrait
        self.color = color
        self.options = options
        self.png = png
    }

    @MainActor
    private static func render(_ artwork: some View) -> Data? {
        guard let image = renderImage(artwork) else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    @MainActor
    private static func renderImage(_ artwork: some View) -> CGImage? {
        let renderer = ImageRenderer(content: artwork)
        renderer.scale = PetAppearanceArtwork.exportScale
        renderer.isOpaque = true
        return renderer.cgImage
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
            .suggestedFileName("小猫卡片.png")
    }
}

fileprivate protocol AppearanceCardChoice: CaseIterable, Hashable, RawRepresentable where RawValue == String {
    var title: String { get }
}

fileprivate struct AppearanceCardCopy {
    var header = ""
    var title = ""
    var footer = ""

    var normalized: Self {
        func line(_ string: String, limit: Int) -> String {
            String(string.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(limit))
        }
        return Self(header: line(header, limit: 24), title: line(title, limit: 42), footer: line(footer, limit: 72))
    }
}

fileprivate struct AppearanceCardOptions {
    var composition: Composition = .fullBody
    var format: Format = .poster
    var finish: Finish = .original
    var copy: AppearanceCardCopy?
    var silverOriginal = false

    enum Composition: String, AppearanceCardChoice {
        case fullBody, halfFace, fullFace
        var title: String {
            switch self {
            case .fullBody: "全身"
            case .halfFace: "半脸"
            case .fullFace: "全脸"
            }
        }
    }

    enum Format: String, AppearanceCardChoice {
        case poster, album
        var title: String {
            switch self {
            case .poster: "海报 4:5"
            case .album: "专辑 1:1"
            }
        }

        var height: CGFloat {
            self == .album ? PetAppearanceArtwork.width : PetAppearanceArtwork.height
        }
    }

    enum Finish: String, AppearanceCardChoice {
        case original, softDither, silver
        var title: String {
            switch self {
            case .original: "原色印刷"
            case .softDither: "柔光颗粒"
            case .silver: "银盐黑白"
            }
        }
    }
}

fileprivate enum AppearanceCardPalette: String, CaseIterable {
    case sky, pomelo, apricot, lilac
    case butter, lagoon, blossom, oat

    var title: String {
        switch self {
        case .sky: "晴蓝"
        case .pomelo: "青柚绿"
        case .apricot: "暖杏桃"
        case .lilac: "浅丁香"
        case .butter: "奶油黄"
        case .lagoon: "清湖青"
        case .blossom: "樱花粉"
        case .oat: "燕麦白"
        }
    }

    init(pigments: [String]) {
        guard let base = pigments.first.flatMap(Pigment.init) else {
            self = .sky
            return
        }
        let markings = pigments.dropFirst().first.flatMap(Pigment.init)
        if base.brightness < 0.43 {
            self = .apricot
        } else if base.brightness > 0.87 {
            self = .lilac
        } else if base.warmth > 0.08, let markings, markings.warmth < -0.015 {
            self = .pomelo
        } else {
            self = base.warmth > 0.08 ? .sky : .apricot
        }
    }

    var background: Color { Color(pixelHex: highlight) }

    fileprivate var highlight: UInt32 {
        switch self {
        case .sky: 0x9DCDF2
        case .pomelo: 0xC9EBA0
        case .apricot: 0xF7C2AA
        case .lilac: 0xC7B3ED
        case .butter: 0xF8E18D
        case .lagoon: 0x90DACA
        case .blossom: 0xF1B3D3
        case .oat: 0xDBD1BC
        }
    }

    fileprivate var shadow: UInt32 {
        switch self {
        case .sky: 0x172B43
        case .pomelo: 0x1C352F
        case .apricot: 0x412623
        case .lilac: 0x2D2248
        case .butter: 0x382F26
        case .lagoon: 0x15363E
        case .blossom: 0x412739
        case .oat: 0x383227
        }
    }

    fileprivate var silverInk: UInt32 {
        switch self {
        case .sky: 0x3F79A9
        case .pomelo: 0x6C894A
        case .apricot: 0xB76D51
        case .lilac: 0x856DA9
        case .butter: 0xA28245
        case .lagoon: 0x428D85
        case .blossom: 0xAB6384
        case .oat: 0x867B67
        }
    }

    func posterTones(for options: AppearanceCardOptions) -> [Color] {
        let silver = options.finish == .silver
        let base = silver ? 0x161719 : shadow
        let bright = silver ? 0xA49F93 : highlight
        return [0.0, 0.12, 0.26, 0.42, 0.62, 0.83, 1.0].map { mix in
            let channels = [16, 8, 0].map { shift in
                let dark = Double((base >> shift) & 0xFF)
                let light = Double((bright >> shift) & 0xFF)
                let tone = dark + (light - dark) * mix
                let ink = Double((silverInk >> shift) & 0xFF)
                let accent = silver && !options.silverOriginal ? (0.20 + 0.43 * mix) * (ink - tone) : 0
                return UInt32((tone + accent).rounded()) << shift
            }
            return Color(pixelHex: channels.reduce(0, |))
        }
    }

    static let ink = Color(pixelHex: 0x202B36)

    private struct Pigment {
        let brightness: Double
        let warmth: Double

        init?(_ hex: String) {
            guard hex.first == "#", hex.count == 7, let rgb = UInt32(hex.dropFirst(), radix: 16) else { return nil }
            let red = Double((rgb >> 16) & 0xFF) / 255
            let green = Double((rgb >> 8) & 0xFF) / 255
            let blue = Double(rgb & 0xFF) / 255
            brightness = 0.2126 * red + 0.7152 * green + 0.0722 * blue
            warmth = red - blue
        }
    }
}

private struct PetAppearanceArtwork: View {
    static let exportScale: CGFloat = 3
    static let width: CGFloat = 320
    static let height: CGFloat = 400

    let sprite: CGImage
    let copy: AppearanceCardCopy
    let palette: AppearanceCardPalette
    let options: AppearanceCardOptions

    private var isSquare: Bool { options.format == .album }
    private var heroHeight: CGFloat { isSquare ? 192 : 254 }
    private var titleHeight: CGFloat { isSquare ? 65 : 79 }

    fileprivate static let paper = Color(pixelHex: 0xFFF3DB)

    private var spriteSize: CGSize {
        let limit = min(290 / CGFloat(sprite.width), heroHeight / CGFloat(sprite.height))
        // Keep source pixels at a whole-number scale in the exported PNG.
        let grid = options.finish == .original ? 1 : CGFloat(PetCoverSprite.grainScale)
        let scale = limit * Self.exportScale * grid
        let pointsPerPixel = (scale >= 1 ? scale.rounded(.down) : scale) / Self.exportScale / grid
        return CGSize(width: CGFloat(sprite.width) * pointsPerPixel,
                      height: CGFloat(sprite.height) * pointsPerPixel)
    }

    var body: some View {
        VStack(spacing: 0) {
            AppearanceCardMasthead(text: copy.header)
                .frame(height: 15)
                .padding(.bottom, isSquare ? 4 : 8)

            Image(decorative: sprite, scale: Self.exportScale)
                .resizable()
                .interpolation(.none)
                .frame(width: spriteSize.width, height: spriteSize.height)
                .frame(width: Self.width, height: heroHeight, alignment: .bottom)

            AppearanceCardHeadline(text: copy.title, size: isSquare ? 43 : 54,
                                   wrappedSize: isSquare ? 27 : 34)
                .padding(.horizontal, 21)
                .frame(maxWidth: .infinity)
                .frame(height: titleHeight)

            AppearanceCardCredits(text: copy.footer)
                .padding(.horizontal, 22)
                .frame(height: 20)
        }
        .padding(.top, isSquare ? 11 : 16)
        .frame(width: Self.width, height: options.format.height, alignment: .top)
        .foregroundStyle(Self.paper)
        .background {
            PetPosterDither(tones: palette.posterTones(for: options), options: options)
        }
        .environment(\.colorScheme, .light)
    }
}

private struct AppearanceCardMasthead: View {
    let text: String
    var centered = true

    var body: some View {
        if !text.isEmpty {
            HStack(spacing: 10) {
                if centered { rule }
                Text(verbatim: text)
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(text.count <= 8 ? 3.2 : 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.64)
                if centered { rule }
            }
        } else {
            Color.clear.frame(width: 0, height: 0)
        }
    }

    private var rule: some View {
        Rectangle().frame(width: 18, height: 1).opacity(0.46)
    }
}

private struct AppearanceCardHeadline: View {
    private static let font = NSFont(name: "STSongti-SC-Black", size: 54)
        ?? NSFont.systemFont(ofSize: 54, weight: .heavy)

    let text: String
    let size: CGFloat
    let wrappedSize: CGFloat
    var lines = 2
    var alignment: TextAlignment = .center

    var body: some View {
        if !text.isEmpty {
            ViewThatFits(in: .horizontal) {
                headline(text, size: size)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                headline(wrappedTitle, size: wrappedSize)
                    .lineLimit(wrappedLines)
                    .minimumScaleFactor(0.38)
            }
            .multilineTextAlignment(alignment)
        } else {
            Color.clear.frame(width: 0, height: 0)
        }
    }

    private var wrappedLines: Int { lines == 3 && text.count > 33 ? 4 : lines }

    private var wrappedTitle: String {
        guard wrappedLines != 3 else { return text }
        var remaining = Array(text)[...]
        return (1...wrappedLines).reversed().map { linesLeft in
            guard linesLeft > 1 else { return String(remaining).trimmingCharacters(in: .whitespacesAndNewlines) }
            let ideal = (remaining.count + linesLeft - 1) / linesLeft
            let center = remaining.startIndex + ideal
            let cut = remaining.indices
                .filter { remaining[$0].isWhitespace && abs($0 - center) <= ideal / 3 }
                .min { abs($0 - center) < abs($1 - center) } ?? center
            let line = String(remaining[..<cut]).trimmingCharacters(in: .whitespacesAndNewlines)
            remaining = remaining[cut...]
            return line
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
    }

    private func headline(_ content: String, size: CGFloat) -> Text {
        Text(verbatim: content)
            .font(Font(Self.font.withSize(size)))
            .tracking(text.count <= 6 ? 1.8 : 0.65)
    }
}

private struct AppearanceCardCredits: View {
    let text: String
    var stacked = false
    var alignment: TextAlignment = .center
    var ink = PetAppearanceArtwork.paper.opacity(0.84)

    var body: some View {
        if !text.isEmpty {
            Text(verbatim: stacked ? text.replacingOccurrences(of: " · ", with: "\n") : text)
                .font(.system(size: stacked ? 9.5 : 10.5, weight: .medium))
                .tracking(0.45)
                .multilineTextAlignment(alignment)
                .lineSpacing(3)
                .lineLimit(stacked ? 2 : 1)
                .minimumScaleFactor(0.52)
                .foregroundStyle(ink)
        } else {
            Color.clear.frame(width: 0, height: 0)
        }
    }
}

private struct PetHalfFaceArtwork: View {
    let sprite: CGImage
    let portrait: PetSharePortrait
    let copy: AppearanceCardCopy
    let palette: AppearanceCardPalette
    let options: AppearanceCardOptions

    private var width: CGFloat { PetAppearanceArtwork.width }
    private var isSquare: Bool { options.format == .album }
    var body: some View {
        let textOnRight = portrait.showsRightEye
        let horizontal: HorizontalAlignment = textOnRight ? .trailing : .leading
        let textAlignment: TextAlignment = textOnRight ? .trailing : .leading
        let edge: Alignment = textOnRight ? .trailing : .leading
        let captionWidth: CGFloat = 110
        let captionInset: CGFloat = 24
        let spriteWidth: CGFloat = if textOnRight {
            isSquare ? 368 : 380
        } else {
            isSquare ? 416 : 450
        }
        let x = textOnRight ? width - captionWidth - captionInset - 4 - spriteWidth
            : width - (spriteWidth * 0.435).rounded()
        return ZStack(alignment: .topLeading) {
            coverSprite(sprite, width: spriteWidth)
                .offset(x: x, y: isSquare ? -35 : -25)
            VStack(alignment: horizontal, spacing: 0) {
                AppearanceCardMasthead(text: copy.header, centered: false)
                    .frame(height: 14)
                Spacer(minLength: 0)
                VStack(alignment: horizontal, spacing: 9) {
                    AppearanceCardHeadline(text: copy.title, size: 25, wrappedSize: 20,
                                           lines: 3, alignment: textAlignment)
                    AppearanceCardCredits(text: copy.footer, stacked: true, alignment: textAlignment)
                }
                .frame(maxWidth: .infinity, alignment: edge)
            }
            .frame(width: captionWidth)
            .padding(.top, 25)
            .padding(.bottom, isSquare ? 33 : 44)
            .padding(.horizontal, captionInset)
            .frame(width: width, height: options.format.height, alignment: edge)
        }
        .frame(width: width, height: options.format.height, alignment: .topLeading)
        .clipped()
        .foregroundStyle(PetAppearanceArtwork.paper)
        .background {
            PetPosterDither(tones: palette.posterTones(for: options), options: options, portraitOnLeft: textOnRight)
        }
        .environment(\.colorScheme, .light)
    }
}

private struct PetFullFaceArtwork {
    let sprite: CGImage
    let portrait: PetSharePortrait
    let copy: AppearanceCardCopy
    let palette: AppearanceCardPalette
    let options: AppearanceCardOptions

    private let mastheadHeight: CGFloat = 31
    private let footerHeight: CGFloat = 16
    private let captionGap: CGFloat = 3
    private var width: CGFloat { PetAppearanceArtwork.width }
    private var height: CGFloat { options.format.height }
    private var isSquare: Bool { options.format == .album }
    private var captionWidth: CGFloat { width - 56 }
    private var bottomInset: CGFloat { isSquare ? 18 : 23 }
    private var titleHeight: CGFloat { isSquare ? 56 : 64 }
    private var titleSize: CGFloat { isSquare ? 38 : 43 }

    var plate: some View {
        let aspect = CGFloat(sprite.width) / CGFloat(sprite.height)
        let minimumWidth: CGFloat = portrait.hasHeadwear ? (isSquare ? 310 : 326) : (isSquare ? 348 : 372)
        let bleed = (height - mastheadHeight + 24) * aspect
        let spriteWidth = max(minimumWidth, bleed)
        return VStack(spacing: 0) {
            AppearanceCardMasthead(text: copy.header)
                .padding(.horizontal, 24)
                .frame(height: mastheadHeight)
            coverSprite(sprite, width: spriteWidth)
        }
        .frame(width: width, height: height, alignment: .top)
        .clipped()
        .foregroundStyle(PetAppearanceArtwork.paper)
        .background { PetPosterDither(tones: palette.posterTones(for: options), options: options) }
        .environment(\.colorScheme, .light)
    }

    func captioned(_ plate: CGImage) -> some View {
        let footerCenter = height - bottomInset - footerHeight / 2
        let titleCenter = footerCenter - footerHeight / 2 - captionGap - titleHeight / 2
        let titleSampleWidth = min(captionWidth, max(44, CGFloat(copy.title.count) * titleSize))
        let footerSampleWidth = min(captionWidth, max(44, CGFloat(copy.footer.count) * 9))
        return Image(decorative: plate, scale: PetAppearanceArtwork.exportScale)
            .interpolation(.none)
            .overlay(alignment: .bottom) {
                VStack(spacing: captionGap) {
                    if copy.title.isEmpty {
                        Color.clear.frame(height: titleHeight)
                    } else {
                        let ink = CoverCaptionInk(plate: plate, area: sampleArea(width: titleSampleWidth,
                                                                                 y: titleCenter, height: titleHeight - 14),
                                                  minimumContrast: 3)
                        ink.styled { color in
                            AppearanceCardHeadline(text: copy.title, size: titleSize, wrappedSize: isSquare ? 24 : 28)
                                .foregroundStyle(color)
                                .frame(width: captionWidth, height: titleHeight)
                        }
                    }
                    if copy.footer.isEmpty {
                        Color.clear.frame(height: footerHeight)
                    } else {
                        let ink = CoverCaptionInk(plate: plate, area: sampleArea(width: footerSampleWidth,
                                                                                 y: footerCenter, height: 12),
                                                  minimumContrast: 4.5)
                        ink.styled { color in
                            AppearanceCardCredits(text: copy.footer, ink: color)
                                .frame(width: captionWidth, height: footerHeight)
                        }
                    }
                }
                .padding(.bottom, bottomInset)
            }
    }

    private func sampleArea(width: CGFloat, y: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: (self.width - width) / 2, y: y - height / 2, width: width, height: height)
    }
}

private func coverSprite(_ sprite: CGImage, width: CGFloat) -> some View {
    Image(decorative: sprite, scale: PetAppearanceArtwork.exportScale)
        .resizable()
        .interpolation(.none)
        .frame(width: width, height: width * CGFloat(sprite.height) / CGFloat(sprite.width))
}

private struct CoverCaptionInk {
    private static let dark = Color(pixelHex: 0x261B20)
    private let foreground: Color
    private let edge: Color?

    init(plate: CGImage, area: CGRect, minimumContrast: Double) {
        // Sample the printed pixels under each line so a change of coat or finish can change the ink.
        let scale = PetAppearanceArtwork.exportScale
        let crop = plate.cropping(to: area.applying(CGAffineTransform(scaleX: scale, y: scale)).integral)
        let columns = 48
        let rows = 12
        guard let crop, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let bitmap = CGContext(data: nil, width: columns, height: rows, bitsPerComponent: 8,
                                     bytesPerRow: columns * 4, space: space,
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let pixels = bitmap.data?.assumingMemoryBound(to: UInt8.self) else {
            foreground = PetAppearanceArtwork.paper
            edge = Self.dark
            return
        }
        bitmap.interpolationQuality = .none
        bitmap.draw(crop, in: CGRect(x: 0, y: 0, width: columns, height: rows))

        func linear(_ byte: UInt8) -> Double {
            let value = Double(byte) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        func luminance(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Double {
            0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        let dark = luminance(0x26, 0x1B, 0x20)
        let light = luminance(0xFF, 0xF3, 0xDB)
        var darkScore = 0.0
        var lightScore = 0.0
        var darkWeak = 0
        var lightWeak = 0
        for offset in stride(from: 0, to: columns * rows * 4, by: 4) {
            let fur = luminance(pixels[offset], pixels[offset + 1], pixels[offset + 2])
            let darkContrast = (max(dark, fur) + 0.05) / (min(dark, fur) + 0.05)
            let lightContrast = (max(light, fur) + 0.05) / (min(light, fur) + 0.05)
            darkScore += min(darkContrast, 7)
            lightScore += min(lightContrast, 7)
            if darkContrast < minimumContrast { darkWeak += 1 }
            if lightContrast < minimumContrast { lightWeak += 1 }
        }
        let useDark = darkScore >= lightScore
        foreground = useDark ? Self.dark : PetAppearanceArtwork.paper
        let opposite = useDark ? PetAppearanceArtwork.paper : Self.dark
        let weakSamples = useDark ? darkWeak : lightWeak
        edge = weakSamples > columns * rows / 24 ? opposite.opacity(0.86) : nil
    }

    func styled<Content: View>(@ViewBuilder _ text: (Color) -> Content) -> some View {
        text(foreground)
            .background {
                if let edge {
                    let distance: CGFloat = 2 / PetAppearanceArtwork.exportScale
                    ZStack {
                        text(edge).offset(x: -distance)
                        text(edge).offset(x: distance)
                        text(edge).offset(y: -distance)
                        text(edge).offset(y: distance)
                    }
                }
            }
    }
}

private enum PetCoverSprite {
    static let grainScale = 4

    private struct RGB {
        var red: Double
        var green: Double
        var blue: Double

        init(_ red: Double, _ green: Double, _ blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        init(hex: UInt32) {
            self.init(Double((hex >> 16) & 255) / 255, Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255)
        }

        var luma: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }

        func mixed(with tint: Self, amount: Double) -> Self {
            Self(red + (tint.red - red) * amount,
                 green + (tint.green - green) * amount,
                 blue + (tint.blue - blue) * amount)
        }
    }

    private static func silverPrint(ink: RGB?) -> [RGB] {
        let black = RGB(hex: 0x131518)
        let white = RGB(hex: 0xFAF6EB)
        return (0...11).map { step in
            let tone = Double(step) / 11
            let silver = black.mixed(with: white, amount: tone)
            guard let ink else { return silver }
            // Keep contrast from silver; introduce ink hue away from the black and paper endpoints.
            let chroma = 4 * tone * (1 - tone) * 0.94
            func tinted(_ base: Double, _ inkChannel: Double) -> Double {
                min(1, max(0, base + (inkChannel - ink.luma) * chroma))
            }
            return RGB(tinted(silver.red, ink.red), tinted(silver.green, ink.green), tinted(silver.blue, ink.blue))
        }
    }

    static func render(_ source: CGImage, palette: AppearanceCardPalette, options: AppearanceCardOptions) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let format = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(data: nil, width: source.width, height: source.height,
                                      bitsPerComponent: 8, bytesPerRow: source.width * 4,
                                      space: space, bitmapInfo: format),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))

        // Subpixels carry the print texture while the silhouette remains on the source grid.
        let scale = grainScale
        let width = source.width * scale
        let height = source.height * scale
        var result = Data(count: width * height * 4)
        let cool = RGB(hex: palette.shadow)
        let paper = RGB(hex: 0xFFF2DA)
        let printTones = silverPrint(ink: options.silverOriginal ? nil : RGB(hex: palette.silverInk))

        result.withUnsafeMutableBytes { bytes in
            let target = bytes.bindMemory(to: UInt8.self)
            for y in 0..<height {
                let v = Double(y) / Double(height)
                for x in 0..<width {
                    let original = ((y / scale) * source.width + x / scale) * 4
                    let alpha = pixels[original + 3]
                    guard alpha > 0 else { continue }
                    let originalColor = RGB(Double(pixels[original]) / Double(alpha),
                                            Double(pixels[original + 1]) / Double(alpha),
                                            Double(pixels[original + 2]) / Double(alpha))
                    let u = Double(x) / Double(width)
                    let threshold = PetPosterDither.threshold(row: y, column: x)
                    let color: RGB
                    if options.finish == .softDither {
                        let distance = hypot((u - 0.35) / 0.90, (v - 0.36) / 0.87)
                        let shade = min(1, max(0, (distance - 0.16) / 0.67))
                        let tone = originalColor.luma
                        let midtone = max(0, 1 - abs(tone - 0.48) * 2.2)
                        let density = (0.05 + shade * 0.33) * midtone
                        let lit = originalColor.mixed(with: paper, amount: (1 - shade) * 0.065 * (1 - tone))
                        color = lit.mixed(with: cool, amount: 0.075 * shade + (threshold < density ? 0.11 : 0))
                    } else {
                        let tone = originalColor.luma
                        let light = max(0, 1 - hypot((u - 0.28) / 0.92, (v - 0.28) / 0.94))
                        let value = min(1, max(0, (tone - 0.06) * 1.095 + (light - 0.53) * 0.21))
                        let level = value * Double(printTones.count - 1)
                        let lower = Int(level)
                        let upper = min(lower + 1, printTones.count - 1)
                        let continuous = printTones[lower].mixed(with: printTones[upper],
                                                                  amount: level - Double(lower))
                        let stepped = printTones[Int(level + threshold)]
                        let midtone = max(0, 1 - abs(tone - 0.44) * 2.35)
                        color = continuous.mixed(with: stepped, amount: midtone * (0.42 + (1 - light) * 0.50))
                    }

                    let destination = (y * width + x) * 4
                    target[destination] = UInt8((color.red * Double(alpha)).rounded())
                    target[destination + 1] = UInt8((color.green * Double(alpha)).rounded())
                    target[destination + 2] = UInt8((color.blue * Double(alpha)).rounded())
                    target[destination + 3] = alpha
                }
            }
        }
        guard let provider = CGDataProvider(data: result as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: format),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

private struct PetPosterDither: View {
    let tones: [Color]
    let options: AppearanceCardOptions
    var portraitOnLeft = false

    private static let thresholds = [
        [0, 32, 8, 40, 2, 34, 10, 42], [48, 16, 56, 24, 50, 18, 58, 26],
        [12, 44, 4, 36, 14, 46, 6, 38], [60, 28, 52, 20, 62, 30, 54, 22],
        [3, 35, 11, 43, 1, 33, 9, 41], [51, 19, 59, 27, 49, 17, 57, 25],
        [15, 47, 7, 39, 13, 45, 5, 37], [63, 31, 55, 23, 61, 29, 53, 21]
    ]

    static func threshold(row: Int, column: Int) -> Double {
        let order = (Double(thresholds[row % 8][column % 8]) + 0.5) / 64
        let hash = (UInt32(row + 19) &* 668265263) ^ (UInt32(column + 43) &* 374761393)
        let grain = Double((hash ^ (hash >> 13)) % 1024) / 1024
        return order * 0.76 + grain * 0.24
    }

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(tones[0]))
            var paths = Array(repeating: Path(), count: tones.count)
            let step: CGFloat = 2
            for (row, y) in stride(from: CGFloat.zero, to: size.height, by: step).enumerated() {
                let v = y / size.height
                for (column, x) in stride(from: CGFloat.zero, to: size.width, by: step).enumerated() {
                    let u = x / size.width
                    let distance: CGFloat
                    let strength: CGFloat
                    switch options.composition {
                    case .fullBody:
                        distance = hypot((u - 0.50) / 0.66, (v - 0.37) / 0.54)
                        strength = 1
                    case .halfFace:
                        distance = hypot((u - (portraitOnLeft ? 0.16 : 0.84)) / 0.89, (v - 0.31) / 0.66)
                        strength = 0.42
                    case .fullFace:
                        distance = hypot((u - 0.54) / 0.77, (v - 0.32) / 0.83)
                        strength = 0.69
                    }
                    let fade = min(1, max(0, (distance - 0.05) / 1.04))
                    let contrast: CGFloat = options.finish == .original ? 1 : 0.73
                    let light = strength * contrast * (1 - fade * fade * (3 - 2 * fade))
                    let level = Int(light * CGFloat(tones.count - 1) + CGFloat(Self.threshold(row: row, column: column)))
                    if level > 0 {
                        paths[level].addRect(CGRect(x: x, y: y, width: step, height: step))
                    }
                }
            }
            for level in 1..<tones.count {
                context.fill(paths[level], with: .color(tones[level]))
            }
        }
    }
}

struct PetAppearanceCardSheet: View {
    let palette: PixelPalette
    @Environment(\.dismiss) private var dismiss
    @State private var card: PetAppearanceShareCard
    @State private var showingSave = false
    @State private var showingSaveError = false
    @State private var showingRenderError = false
    @State private var editingCopy = false
    @State private var copyDraft = AppearanceCardCopy()

    init(card: PetAppearanceShareCard, palette: PixelPalette) {
        _card = State(initialValue: card)
        self.palette = palette
    }

    var body: some View {
        VStack(spacing: 12) {
            WorkbenchCardHeading(title: "小猫卡片", glyph: .workbenchCat, palette: palette) {
                colorPicker
            }

            VStack(spacing: 5) {
                choiceRow("构图", id: "composition", selection: \.composition)
                choiceRow("尺寸", id: "format", selection: \.format)
                choiceRow("风格", id: "finish", selection: \.finish)
            }

            if let image = NSImage(data: card.png) {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 254, height: 254 * card.options.format.height / PetAppearanceArtwork.width)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .frame(height: 317.5)
                    .accessibilityLabel(card.title + "的小猫卡片")
                    .accessibilityIdentifier("appearance-card-preview")
            }

            HStack {
                Button("关闭") { dismiss() }
                    .workbenchButton(palette: palette, quiet: true)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("appearance-card-close")
                Button("编辑文案") {
                    copyDraft = card.editableCopy
                    editingCopy = true
                }
                .workbenchButton(palette: palette, quiet: true)
                .accessibilityIdentifier("appearance-card-edit-copy")
                .popover(isPresented: $editingCopy, arrowEdge: .top) { copyEditor }
                .disabled(showingSave)
                Spacer()
                ShareLink(item: card, preview: SharePreview(card.title + "的小猫卡片")) {
                    HStack(spacing: 6) {
                        PixelGlyph(kind: .workbenchShare, color: palette.inkSoft, size: 12)
                        Text("分享")
                    }
                }
                .workbenchButton(palette: palette)
                .accessibilityIdentifier("appearance-card-share")
                Button("保存图片") { showingSave = true }
                    .workbenchButton(palette: palette, prominent: true)
                    .accessibilityIdentifier("appearance-card-save")
            }
        }
        .padding(18)
        .frame(width: 448)
        .background(palette.panel)
        .fileExporter(isPresented: $showingSave, document: CardPNG(png: card.png), contentType: .png,
                      defaultFilename: "小猫卡片") { result in
            if case .failure = result { showingSaveError = true }
        }
        .alert("无法保存小猫卡片", isPresented: $showingSaveError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请检查目标文件夹的写入权限，或换个位置再试。")
        }
        .alert("无法更新小猫卡片", isPresented: $showingRenderError) {
            Button("好", role: .cancel) {}
        }
    }

    private var copyEditor: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("编辑卡片文案").font(WorkbenchTypography.body(.semibold))
            copyField("页眉", id: "header", text: $copyDraft.header)
            copyField("标题", id: "title", text: $copyDraft.title)
            copyField("底部小字", id: "footer", text: $copyDraft.footer)
            Text("留空即可隐藏文字")
                .font(WorkbenchTypography.supporting())
                .foregroundStyle(palette.inkSoft)
            HStack {
                Button("恢复默认") { applyCopy(nil) }
                    .workbenchButton(palette: palette, quiet: true)
                    .accessibilityIdentifier("appearance-card-copy-reset")
                Spacer()
                Button("完成") { applyCopy(copyDraft.normalized) }
                    .workbenchButton(palette: palette, prominent: true)
                    .accessibilityIdentifier("appearance-card-copy-apply")
            }
        }
        .padding(16)
        .frame(width: 330)
        .background(palette.panel)
    }

    private func copyField(_ label: String, id: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(label).frame(width: 60, alignment: .leading)
            PixelTextField(text: text, placeholder: label, palette: palette)
                .accessibilityIdentifier("appearance-card-copy-" + id)
        }
        .font(WorkbenchTypography.body())
    }

    private func applyCopy(_ copy: AppearanceCardCopy?) {
        guard let updated = card.adapting({ $0.copy = copy }) else {
            showingRenderError = true
            editingCopy = false
            return
        }
        card = updated
        editingCopy = false
    }

    private func choiceRow<Choice: AppearanceCardChoice>(
        _ label: String, id: String, selection: WritableKeyPath<AppearanceCardOptions, Choice>
    ) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(WorkbenchTypography.supporting())
                .foregroundStyle(palette.inkSoft)
                .frame(width: 37, alignment: .leading)
            ForEach(Array(Choice.allCases), id: \.self) { option in
                let selected = card.options[keyPath: selection] == option
                Button {
                    guard !selected else { return }
                    if let updated = card.adapting({ $0[keyPath: selection] = option }) {
                        card = updated
                    } else {
                        showingRenderError = true
                    }
                } label: {
                    Text(option.title)
                        .frame(maxWidth: .infinity)
                }
                .workbenchButton(palette: palette, selected: selected)
                .accessibilityLabel(label + " · " + option.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("appearance-card-" + id + "-" + option.rawValue)
            }
        }
        .disabled(showingSave)
    }

    private var colorPicker: some View {
        let silver = card.options.finish == .silver
        let label = silver ? "银盐色调" : "卡片底色"
        return HStack(spacing: silver ? 3 : 4) {
            Text(label)
                .font(WorkbenchTypography.supporting())
                .foregroundStyle(palette.inkSoft)
                .fixedSize()
                .padding(.trailing, 4)
                .accessibilityHidden(true)
            if silver {
                colorSwatch(Color(pixelHex: 0xE4E0D8), title: "原色", label: label,
                            id: "silverOriginal", selected: card.options.silverOriginal, compact: true) {
                    guard !card.options.silverOriginal else { return }
                    guard let updated = card.adapting({ $0.silverOriginal = true }) else {
                        showingRenderError = true
                        return
                    }
                    card = updated
                }
            }
            ForEach(AppearanceCardPalette.allCases, id: \.self) { color in
                let selected = card.color == color && !(silver && card.options.silverOriginal)
                colorSwatch(color.background, title: color.title, label: label,
                            id: color.rawValue, selected: selected, compact: silver) {
                    selectColor(color)
                }
            }
        }
        .disabled(showingSave)
    }

    private func colorSwatch(_ color: Color, title: String, label: String,
                             id: String, selected: Bool, compact: Bool, action: @escaping () -> Void) -> some View {
        return Button(action: action) {
            WorkbenchColorChip(palette: palette, side: compact ? 21 : 24, selected: selected,
                               legend: id == "silverOriginal" ? "原" : nil) { color }
                .padding(compact ? 2 : 3)
                .contentShape(Rectangle())
        }
        .workbenchButton(palette: palette, selected: selected, card: true, quiet: true)
        .accessibilityLabel(label + " · " + title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("appearance-card-color-" + id)
        .help(title)
    }

    private func selectColor(_ color: AppearanceCardPalette) {
        let originalSilver = card.options.finish == .silver && card.options.silverOriginal
        guard originalSilver || color != card.color else { return }
        guard let updated = card.recolored(color) else {
            showingRenderError = true
            return
        }
        card = updated
    }
}

private struct CardPNG: FileDocument {
    static let readableContentTypes: [UTType] = [.png]
    let png: Data

    init(png: Data) { self.png = png }

    init(configuration: ReadConfiguration) throws {
        guard let png = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.png = png
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: png)
    }
}
