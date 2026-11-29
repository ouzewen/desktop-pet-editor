import AppKit
import SwiftUI

// MARK: - Font

enum PixelFont {
    static let postScriptName = "Ark-Pixel-12px-Mono-zh-Hans-Regular"

    static func font(_ size: CGFloat = 12) -> Font {
        .custom(postScriptName, size: size)
    }
}

extension Color {
    init(pixelHex value: UInt32) {
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

// MARK: - Palette

struct PixelPalette {
    let background: Color
    let backgroundAlt: Color
    let panel: Color
    let panelAlt: Color
    let panelDeep: Color
    let border: Color
    let borderSoft: Color
    let ink: Color
    let inkSoft: Color
    let accent: Color
    let accentDeep: Color
    let green: Color
    let red: Color
    let shadow: Color

    static func of(_ scheme: ColorScheme) -> PixelPalette {
        scheme == .dark ? dark : light
    }

    static func workbench(_ scheme: ColorScheme) -> PixelPalette {
        let dark = scheme == .dark
        return PixelPalette(
            background: Color(pixelHex: dark ? 0x24211E : 0xEEE8DF),
            backgroundAlt: Color(pixelHex: dark ? 0x292521 : 0xF5F0E5),
            panel: Color(pixelHex: dark ? 0x2D2925 : 0xFCFAF5),
            panelAlt: Color(pixelHex: dark ? 0x38312B : 0xF3EDE3),
            panelDeep: Color(pixelHex: dark ? 0x211E1B : 0xEDE1CB),
            border: Color(pixelHex: dark ? 0x5A4D40 : 0xAF8D59),
            borderSoft: Color(pixelHex: dark ? 0x51453B : 0xDFD4C2),
            ink: Color(pixelHex: dark ? 0xF6F0E4 : 0x302A24),
            inkSoft: Color(pixelHex: dark ? 0xC8B9A9 : 0x6D5D4C),
            accent: Color(pixelHex: dark ? 0xCFAB76 : 0xA47642),
            accentDeep: Color(pixelHex: dark ? 0xE8BC83 : 0x8E542B),
            green: Color(pixelHex: dark ? 0xA0B981 : 0x5C8238),
            red: Color(pixelHex: dark ? 0xE39783 : 0x9F4E37),
            shadow: Color(pixelHex: dark ? 0x171411 : 0x4A3314)
        )
    }

    private static let light = PixelPalette(
        background: Color(pixelHex: 0xE7C98B),
        backgroundAlt: Color(pixelHex: 0xDDBB77),
        panel: Color(pixelHex: 0xFBF0D2),
        panelAlt: Color(pixelHex: 0xF1DDB0),
        panelDeep: Color(pixelHex: 0xE3C98F),
        border: Color(pixelHex: 0x5B3A24),
        borderSoft: Color(pixelHex: 0xC9A86F),
        ink: Color(pixelHex: 0x3F2A1A),
        inkSoft: Color(pixelHex: 0x7A5B3C),
        accent: Color(pixelHex: 0xE9A53C),
        accentDeep: Color(pixelHex: 0xC27A22),
        green: Color(pixelHex: 0x6C9B45),
        red: Color(pixelHex: 0xB54A3C),
        shadow: Color(pixelHex: 0x3A2517)
    )

    private static let dark = PixelPalette(
        background: Color(pixelHex: 0x2B2118),
        backgroundAlt: Color(pixelHex: 0x33271C),
        panel: Color(pixelHex: 0x3B2D20),
        panelAlt: Color(pixelHex: 0x463628),
        panelDeep: Color(pixelHex: 0x2F241A),
        border: Color(pixelHex: 0x120C07),
        borderSoft: Color(pixelHex: 0x6B4E33),
        ink: Color(pixelHex: 0xF4E3C0),
        inkSoft: Color(pixelHex: 0xC7A97C),
        accent: Color(pixelHex: 0xE9A53C),
        accentDeep: Color(pixelHex: 0xA96A1E),
        green: Color(pixelHex: 0x7FAE57),
        red: Color(pixelHex: 0xC45A4B),
        shadow: Color(pixelHex: 0x0E0905)
    )
}

// MARK: - Shapes

struct PixelBox: Shape {
    var corner: CGFloat = 4
    var insetAmount: CGFloat = 0

    init(corner: CGFloat = 4, inset: CGFloat = 0) {
        self.corner = corner
        self.insetAmount = inset
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let c = min(corner, min(r.width, r.height) / 2)
        var path = Path()
        guard r.width > 0, r.height > 0 else { return path }
        path.move(to: CGPoint(x: r.minX + c, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX - c, y: r.minY + c))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        path.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY - c))
        path.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX + c, y: r.maxY - c))
        path.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        path.addLine(to: CGPoint(x: r.minX + c, y: r.minY + c))
        path.closeSubpath()
        return path
    }
}

/// A symmetric two-step corner used by the workbench's pressed and selected states.
struct WorkbenchSteppedShape: Shape {
    var step: CGFloat = 2

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let s = min(step, min(rect.width, rect.height) / 4)
        let left = rect.minX, right = rect.maxX
        let top = rect.minY, bottom = rect.maxY
        let points: [(CGFloat, CGFloat)] = [
            (left + 2*s, top), (right - 2*s, top),
            (right - 2*s, top + s), (right - s, top + s), (right - s, top + 2*s),
            (right, top + 2*s), (right, bottom - 2*s),
            (right - s, bottom - 2*s), (right - s, bottom - s), (right - 2*s, bottom - s),
            (right - 2*s, bottom), (left + 2*s, bottom),
            (left + 2*s, bottom - s), (left + s, bottom - s), (left + s, bottom - 2*s),
            (left, bottom - 2*s), (left, top + 2*s),
            (left + s, top + 2*s), (left + s, top + s), (left + 2*s, top + s)
        ]
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }
}

// MARK: - Backdrop

struct PixelBackdrop: View {
    let palette: PixelPalette

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.background))
            let cell: CGFloat = 10
            var row = 0
            var y: CGFloat = 0
            while y < size.height {
                var column = 0
                var x: CGFloat = 0
                while x < size.width {
                    if (row + column).isMultiple(of: 2) {
                        context.fill(
                            Path(CGRect(x: x, y: y, width: cell, height: cell)),
                            with: .color(palette.backgroundAlt.opacity(0.55))
                        )
                    }
                    x += cell
                    column += 1
                }
                y += cell
                row += 1
            }
            let frameRect = CGRect(origin: .zero, size: size).insetBy(dx: 8, dy: 8)
            context.stroke(PixelBox(corner: 8).path(in: frameRect), with: .color(palette.shadow.opacity(0.35)), lineWidth: 2)
        }
        .ignoresSafeArea()
    }
}

struct WorkbenchPixelSurface: View {
    @Environment(\.usesWorkbenchWindowStyle) private var windowStyle
    @Environment(\.warmWorkbenchStyle) private var warmWorkbenchStyle
    let palette: PixelPalette
    let fill: Color
    var corner: CGFloat = 5
    var framed = false

    @ViewBuilder var body: some View {
        if warmWorkbenchStyle {
            RoundedRectangle(cornerRadius: 12).fill(fill)
                .shadow(color: palette.shadow.opacity(0.12), radius: 8, y: 3)
                .allowsHitTesting(false).accessibilityHidden(true)
        } else if windowStyle {
            RoundedRectangle(cornerRadius: 10)
                .fill(fill)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.borderSoft, lineWidth: 1))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            PixelBox(corner: corner)
                .fill(fill)
                .overlay(PixelBox(corner: corner, inset: 0.5).stroke(palette.borderSoft, lineWidth: 1))
                .overlay {
                    if framed {
                        PixelBox(corner: corner, inset: 4).stroke(palette.border, lineWidth: 1)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Panel

struct PixelPanel<Content: View>: View {
    @Environment(\.workbenchChrome) private var workbenchChrome
    let palette: PixelPalette
    var padding: CGFloat
    private let content: Content

    init(palette: PixelPalette, padding: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.palette = palette
        self.padding = padding
        self.content = content()
    }

    @ViewBuilder var body: some View {
        if workbenchChrome {
            content.padding(padding)
                .background(WorkbenchPixelSurface(palette: palette, fill: palette.panel))
        } else {
            content
            .padding(padding)
            .background(PixelBox(corner: 4).fill(palette.panel))
            .overlay(PixelBox(corner: 4).stroke(palette.border, lineWidth: 3))
            .overlay(PixelBox(corner: 2, inset: 4).stroke(palette.borderSoft.opacity(0.55), lineWidth: 1))
                .background(PixelBox(corner: 4).fill(palette.shadow).offset(x: 3, y: 3))
        }
    }
}

struct WorkbenchCardHeading<Actions: View>: View {
    let title: String
    let glyph: PixelIconKind
    let palette: PixelPalette
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(spacing: 7) {
            PixelGlyph(kind: glyph, color: palette.accentDeep, size: 12)
            Text(title)
                .font(WorkbenchTypography.body(.semibold))
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            actions()
        }
    }
}

struct WorkbenchCardIconButton: View {
    let glyph: PixelIconKind
    let title: String
    let palette: PixelPalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PixelGlyph(kind: glyph, color: palette.inkSoft, size: 9)
                .frame(width: 12, height: 10)
        }
        .workbenchButton(palette: palette)
        .accessibilityLabel(title)
        .help(title)
    }
}

struct WorkbenchColorChip<Swatch: View>: View {
    let palette: PixelPalette
    let side: CGFloat
    let selected: Bool
    var legend: String? = nil
    @ViewBuilder let swatch: () -> Swatch
    @Environment(\.workbenchPixelLabel) private var pixelLabel

    var body: some View {
        let shape = selected || pixelLabel ? AnyShape(WorkbenchSteppedShape())
                                          : AnyShape(RoundedRectangle(cornerRadius: 5))
        swatch()
            .frame(width: side, height: side)
            .clipShape(shape)
            .overlay {
                if selected {
                    PixelGlyph(kind: .check, color: palette.ink, size: 9)
                        .frame(width: 13, height: 13)
                        .background(WorkbenchSteppedShape(step: 1).fill(palette.panel))
                } else if let legend {
                    Text(legend)
                        .font(WorkbenchTypography.supporting(.semibold))
                        .foregroundStyle(palette.ink)
                }
            }
            .accessibilityHidden(true)
    }
}

extension View {
    func workbenchCompanionStyle(_ theme: WorkbenchTheme) -> some View {
        environment(\.workbenchChrome, true)
            .environment(\.usesWorkbenchWindowStyle, true)
            .environment(\.warmWorkbenchStyle, true)
            .environment(\.workbenchTheme, theme)
            .preferredColorScheme(.light)
    }

    func workbenchCardSurface(_ theme: WorkbenchTheme) -> some View {
        let palette = theme.appearancePalette
        return background(WorkbenchPixelSurface(palette: palette, fill: palette.panel))
            .workbenchCompanionStyle(theme)
    }

    func workbenchCardField(palette: PixelPalette, focused: Bool) -> some View {
        background(RoundedRectangle(cornerRadius: 7).fill(palette.panelAlt))
            .overlay {
                if focused {
                    WorkbenchSteppedShape().stroke(palette.accentDeep, lineWidth: 1.5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

struct PixelChecker: View {
    let even: Color
    let odd: Color
    var cell: CGFloat = 12

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(even))
            var row = 0
            var y: CGFloat = 0
            while y < size.height {
                var column = 0
                var x: CGFloat = 0
                while x < size.width {
                    if !(row + column).isMultiple(of: 2) {
                        context.fill(
                            Path(CGRect(x: x, y: y, width: cell, height: cell)),
                            with: .color(odd)
                        )
                    }
                    x += cell
                    column += 1
                }
                y += cell
                row += 1
            }
        }
    }
}

// MARK: - Glyphs

enum PixelIconKind {
    case bell, plus, close, check, paw, eye, keyboard, chevron, chevronUp, arrowLeft, arrowRight, pin, cloud, note, clip, microphone, timer
    case workbenchCat, workbenchWardrobe, workbenchRecord, workbenchBrush, workbenchApply, workbenchSettings
    case workbenchRefresh, workbenchImage, workbenchShare, workbenchProfile, workbenchChevronDown
    case workbenchGlasses, workbenchMoustache, workbenchNose
    case pencil, trash, file, grip, todo, checkbox, shoppingBag
}

struct PixelGlyph: View {
    let kind: PixelIconKind
    var color: Color
    var size: CGFloat = 12

    var body: some View {
        let rows = PixelGlyph.pattern(kind)
        let columns = rows.map(\.count).max() ?? 1
        let cell = size / CGFloat(max(columns, rows.count))
        Canvas { context, _ in
            for (y, row) in rows.enumerated() {
                for (x, character) in row.enumerated() where character == "1" {
                    context.fill(
                        Path(CGRect(
                            x: CGFloat(x) * cell,
                            y: CGFloat(y) * cell,
                            width: cell,
                            height: cell
                        )),
                        with: .color(color)
                    )
                }
            }
        }
        .frame(width: cell * CGFloat(columns), height: cell * CGFloat(rows.count))
        .accessibilityHidden(true)
    }

    private static func pattern(_ kind: PixelIconKind) -> [String] {
        switch kind {
        case .checkbox:
            return ["11111111", "1......1", "1......1", "1......1",
                    "1......1", "1......1", "1......1", "11111111"]
        case .todo:
            return [
                "............", "....1.......", "...11.11111.", "1.11........",
                ".11.........", "............", "............", ".111........",
                ".1.1..11111.", ".111........", "............", "............",
            ]
        case .grip:
            return ["11.11", "11.11", ".....", "11.11", "11.11", ".....", "11.11", "11.11"]
        case .file:
            return [
                "11111...", "1...11..", "1...111.", "1.....1.",
                "1.111.1.", "1.....1.", "1.111.1.", "1111111.",
            ]
        case .shoppingBag:
            return [
                "....1111....", "...11..11...", "...1....1...", "..11111111..",
                "..11....11..", "..11....11..", ".11......11.", ".11......11.",
                ".11......11.", ".11......11.", ".1111111111.", "..11111111..",
            ]
        case .pencil:
            return [
                ".....11.", "....1111", "...11.11", "..11111.",
                ".11111..", "11111...", "1111....", "11......",
            ]
        case .trash:
            return [
                "...11...", "..1111..", "11111111", ".1....1.",
                ".1.11.1.", ".1.11.1.", ".1....1.", ".111111.",
            ]
        case .workbenchCat:
            return [
                ".11......11.", ".1.1....1.1.", ".1..1111..1.", ".1........1.",
                "1..........1", "1..11..11..1", "1..11..11..1", "1.....1....1",
                "1..........1", ".1........1.", "..11111111..", "............",
            ]
        case .workbenchWardrobe:
            return [
                "............", ".1111111111.", ".1...1....1.", ".1...1....1.",
                ".1...1....1.", ".1..11.1..1.", ".1..11.1..1.", ".1...1....1.",
                ".1...1....1.", ".1111111111.", "..1......1..", "............",
            ]
        case .workbenchGlasses:
            return [
                "............", "............", "..11....11..", ".1..1..1..1.",
                "1...1111...1", "1...1..1...1", ".1..1..1..1.", "..11....11..",
                "............", "............", "............", "............",
            ]
        case .workbenchMoustache:
            return [
                "............", "............", "............", ".11......11.",
                "1..1....1..1", "1...1111...1", ".11......11.", "...111111...",
                "............", "............", "............", "............",
            ]
        case .workbenchNose:
            return [
                "............", ".....11.....", "....1..1....", "....1..1....",
                "...1....1...", "..1......1..", ".1........1.", ".111....111.",
                "...11..11...", ".....11.....", "............", "............",
            ]
        case .workbenchRecord:
            return [
                "....1111....", "...111111...", "...11..11...", "...111111...",
                ".1.11..11.1.", ".1.111111.1.", ".1..1111..1.", ".11......11.",
                "..11111111..", ".....11.....", "...111111...", "...111111...",
            ]
        case .workbenchBrush:
            return [
                "........11..", ".......1111.", "......11111.", ".....11111..",
                "....11111...", "...11111....", "..11.11.....", ".11111......",
                ".1111...11..", "1111....11..", "111..11.....", ".....11.....",
            ]
        case .workbenchApply:
            return [
                "........................", "........................", "....1111111111111111....", "....1111111111111111....",
                "..11................11..", "..11................11..", "..11................11..", "..11................11..",
                "..11................11..", "..11................11..", "..11................11..", "..11................11..",
                "..11................11..", "..11................11..", "..11................11..", "..11................11..",
                "....1111111111111111....", "....1111111111111111....", "...........11...........", "...........11...........",
                "........11111111........", "........11111111........", "........................", "........................",
            ]
        case .workbenchSettings:
            return [
                ".........111111.........", ".........111111.........", "..11111..11..11..11111..", "..11111..11..11..11111..",
                "..11...1111..1111...11..", "..11...1111..1111...11..", "..11................11..", "....11............11....",
                "....11....1111....11....", "111111....1111....111111", "111111..11....11..111111", "11......11....11......11",
                "11......11....11......11", "111111..11....11..111111", "111111....1111....111111", "....11....1111....11....",
                "....11............11....", "..11................11..", "..11...1111..1111...11..", "..11...1111..1111...11..",
                "..11111..11..11..11111..", "..11111..11..11..11111..", ".........111111.........", ".........111111.........",
            ]
        case .workbenchRefresh:
            return [
                "........................", "........................", "........................", "........................",
                ".....11....1111.........", ".....11....1111.........", "...111111......11.......", "...111111......11.......",
                ".11..11..11......11.....", ".11..11..11......11.....", ".....11..........11.....", ".....11..........11.....",
                ".....11..........11.....", ".....11..........11.....", ".....11......11..11..11.", ".....11......11..11..11.",
                ".......11......111111...", ".......11......111111...", ".........1111....11.....", ".........1111....11.....",
                "........................", "........................", "........................", "........................",
            ]
        case .workbenchImage:
            return [
                "........................", "........................", "....1111111111111111....", "....1111111111111111....",
                "..11................11..", "..11................11..", "..11....11..........11..", "..11....11..........11..",
                "..11..11..11........11..", "..11..11..11........11..", "..11....11..........11..", "..11....11..........11..",
                "..11............11..11..", "..11............11..11..", "..11......11..11..1111..", "..11......11..11..1111..",
                "..11....11..11......11..", "..11....11..11......11..", "..11..11......11....11..", "..11..11......11....11..",
                "....1111111111111111....", "....1111111111111111....", "........................", "........................",
            ]
        case .workbenchShare:
            return [
                "........................", "........................", "...........11...........", "...........11...........",
                ".........111111.........", ".........111111.........", ".......1111111111.......", ".......1111111111.......",
                "...........11...........", "...........11...........", "...........11...........", "...........11...........",
                "....11111..11..11111....", "....11111..11..11111....", "..11.......11.......11..", "..11.......11.......11..",
                "..11.......11.......11..", "..11.......11.......11..", "..11................11..", "..11................11..",
                "....1111111111111111....", "....1111111111111111....", "........................", "........................",
            ]
        case .workbenchProfile:
            return [
                "........................", "........................", "..11111111111111111111..", "..11111111111111111111..",
                "11....................11", "11....................11", "11....................11", "11....1111....111111..11",
                "11....1111....111111..11", "11....1111............11", "11....1111............11", "11............111111..11",
                "11............111111..11", "11....1111............11", "11....1111............11", "11..11....11..1111....11",
                "11..11....11..1111....11", "11....................11", "11....................11", "11....................11",
                "..11111111111111111111..", "..11111111111111111111..", "........................", "........................",
            ]
        case .workbenchChevronDown:
            return [
                "........................", "........................", "........................", "........................",
                "........................", "........................", "........................", "........................",
                ".....11..........11.....", ".....11..........11.....", ".......11......11.......", ".......11......11.......",
                ".........11..11.........", ".........11..11.........", "...........11...........", "...........11...........",
                "........................", "........................", "........................", "........................",
                "........................", "........................", "........................", "........................",
            ]
        case .bell:
            return [
                "...11...",
                "..1111..",
                ".111111.",
                ".111111.",
                ".111111.",
                "11111111",
                "........",
                "...11...",
            ]
        case .clip:
            return [
                ".111111.",
                "..1111..",
                ".111111.",
                ".1....1.",
                ".1....1.",
                ".1....1.",
                ".111111.",
                "........",
            ]
        case .microphone:
            return [
                "...11...",
                "..1111..",
                "..1111..",
                "1.1111.1",
                "1.1111.1",
                ".111111.",
                "...11...",
                "..1111..",
            ]
        case .timer:
            return [
                "..1111..",
                ".1....1.",
                "1...1..1",
                "1...1..1",
                "1...11.1",
                ".1....1.",
                "..1111..",
                "........",
            ]
        case .note:
            return [
                "...11..",
                "...11..",
                "...11..",
                "...11..",
                ".1111..",
                "1111...",
                ".11....",
            ]
        case .cloud:
            return [
                "..111...",
                ".11111..",
                "11111111",
                "11111111",
                ".111111.",
                "..1111..",
            ]
        case .pin:
            // A staple seen from the front: crown plus two legs, with the
            // clinched tips bent inwards.
            return [
                "11111111",
                "11....11",
                "11....11",
                "11....11",
                "11....11",
                "..1..1..",
            ]
        case .plus:
            return [
                "...11...",
                "...11...",
                "...11...",
                "11111111",
                "11111111",
                "...11...",
                "...11...",
                "...11...",
            ]
        case .close:
            return [
                "11....11",
                ".11..11.",
                "..1111..",
                "...11...",
                "..1111..",
                ".11..11.",
                "11....11",
                "........",
            ]
        case .check:
            return [
                "......11",
                ".....11.",
                "....11..",
                "11..11..",
                ".1111...",
                "..111...",
                "...1....",
                "........",
            ]
        case .paw:
            return [
                "..1...1..",
                ".111.111.",
                ".111.111.",
                "..1...1..",
                "...111...",
                "..11111..",
                ".1111111.",
                "..11111..",
                "...111...",
            ]
        case .eye:
            return [
                "..1111..",
                ".1....1.",
                "1..11..1",
                "1..11..1",
                ".1....1.",
                "..1111..",
                "........",
                "........",
            ]
        case .keyboard:
            return [
                "11111111",
                "1......1",
                "1.1.1.11",
                "1......1",
                "1.1111.1",
                "1......1",
                "11111111",
                "........",
            ]
        case .chevron, .chevronUp:
            let rows = [
                "........",
                "11....11",
                ".11..11.",
                "..1111..",
                "...11...",
                "........",
                "........",
                "........",
            ]
            return kind == .chevronUp ? Array(rows.reversed()) : rows
        case .arrowLeft:
            return [
                "........",
                "...1....",
                "..11....",
                ".1111111",
                ".1111111",
                "..11....",
                "...1....",
                "........",
            ]
        case .arrowRight:
            return [
                "........",
                "....1...",
                "....11..",
                "1111111.",
                "1111111.",
                "....11..",
                "....1...",
                "........",
            ]
        }
    }
}

// MARK: - Buttons

enum WorkbenchTheme: String, CaseIterable, Identifiable {
    case sand, pearl, sage

    var id: Self { self }

    var title: String {
        switch self {
        case .sand: "浅暖沙"
        case .pearl: "暖珍珠灰"
        case .sage: "浅鼠尾草绿"
        }
    }

    var appearancePalette: PixelPalette {
        guard self == .sand else { return windowPalette }
        return PixelPalette(
            background: Color(pixelHex: 0xFAF3E9), backgroundAlt: Color(pixelHex: 0xF2E7D9),
            panel: Color(pixelHex: 0xFFFCF8), panelAlt: Color(pixelHex: 0xFFFAF3),
            panelDeep: Color(pixelHex: 0xFBE8D1), border: Color(pixelHex: 0xAD9074),
            borderSoft: Color(pixelHex: 0xE8D9C4), ink: Color(pixelHex: 0x3A2E24),
            inkSoft: Color(pixelHex: 0x756454), accent: Color(pixelHex: 0xD18A4A),
            accentDeep: Color(pixelHex: 0x8A5832), green: Color(pixelHex: 0x416647),
            red: Color(pixelHex: 0x963D35), shadow: Color(pixelHex: 0x8A5832)
        )
    }

    var windowPalette: PixelPalette {
        let selected: UInt32
        let accent: UInt32
        switch self {
        case .sand:
            (selected, accent) = (0xEDF1E8, 0x3C5149)
        case .pearl:
            (selected, accent) = (0xEDF2F5, 0x435562)
        case .sage:
            (selected, accent) = (0xE2ECD9, 0x456045)
        }
        return PixelPalette(background: .white,
                            backgroundAlt: Color(pixelHex: 0xF4F5F4),
                            panel: .white,
                            panelAlt: Color(pixelHex: 0xF4F5F4),
                            panelDeep: Color(pixelHex: selected),
                            border: Color(pixelHex: 0xABBAAB),
                            borderSoft: Color(pixelHex: 0xE3E7E4),
                            ink: Color(pixelHex: 0x292D2C),
                            inkSoft: Color(pixelHex: 0x626A67),
                            accent: Color(pixelHex: accent),
                            accentDeep: Color(pixelHex: accent),
                            green: Color(pixelHex: 0x416647),
                            red: Color(pixelHex: 0x963D35),
                            shadow: Color(pixelHex: 0x3C5149))
    }

}

private struct WorkbenchThemeKey: EnvironmentKey {
    static let defaultValue: WorkbenchTheme? = nil
}

private struct WorkbenchChromeKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var workbenchTheme: WorkbenchTheme? {
        get { self[WorkbenchThemeKey.self] }
        set { self[WorkbenchThemeKey.self] = newValue }
    }

    var workbenchChrome: Bool {
        get { self[WorkbenchChromeKey.self] }
        set { self[WorkbenchChromeKey.self] = newValue }
    }
}

enum WorkbenchTypography {
    static let pageTitle = Font.system(size: 22, weight: .semibold)
    static let sectionTitle = Font.system(size: 18, weight: .semibold)
    static let bodySize: CGFloat = 14

    static func body(_ weight: Font.Weight = .regular) -> Font {
        .system(size: bodySize, weight: weight)
    }

    static func supporting(_ weight: Font.Weight = .regular) -> Font {
        .system(size: 10, weight: weight)
    }
}

private struct WarmWorkbenchStyleKey: EnvironmentKey {
    static let defaultValue = false
}

private struct WorkbenchPixelLabelKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var warmWorkbenchStyle: Bool {
        get { self[WarmWorkbenchStyleKey.self] }
        set { self[WarmWorkbenchStyleKey.self] = newValue }
    }

    var workbenchPixelLabel: Bool {
        get { self[WorkbenchPixelLabelKey.self] }
        set { self[WorkbenchPixelLabelKey.self] = newValue }
    }
}

struct WorkbenchCardLabel: View {
    let title: String
    @Environment(\.workbenchPixelLabel) private var pixelLabel

    var body: some View {
        Text(title).font(pixelLabel ? PixelFont.font(13) : .system(size: 13, weight: .medium))
    }
}

struct WorkbenchCornerPixels: View {
    let color: Color
    let active: Bool
    var persistent = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            pixels(opposite: false)
                .opacity(active ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: persistent ? 0.13 : 0.07), value: active)
            pixels(opposite: true)
                .opacity(active ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: persistent ? 0.18 : 0.07)
                    .delay(active && persistent ? 0.10 : 0), value: active)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func pixels(opposite: Bool) -> some View {
        Canvas { context, size in
            guard !persistent || min(size.width, size.height) >= 40 else { return }
            let inset: CGFloat = persistent ? 8 : 5
            let points: [(CGFloat, CGFloat)] = persistent
                ? [(0, 0), (4, 0), (8, 0), (12, 0), (16, 0), (2, 3), (6, 3), (10, 3),
                   (0, 6), (4, 6), (8, 6), (2, 9), (6, 10), (0, 13)]
                : [(1, 4), (4, 1), (7, 3), (3, 7)]
            var path = Path()
            for (x, y) in points where inset + x + 2 < size.width && inset + y + 2 < size.height {
                let px = opposite ? size.width - inset - x - 2 : inset + x
                let py = opposite ? size.height - inset - y - 2 : inset + y
                path.addRect(CGRect(x: px, y: py, width: 2, height: 2))
            }
            context.fill(path, with: .color(color.opacity(persistent ? 0.48 : 0.38)))
        }
    }
}

private struct WorkbenchWindowStyleKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var usesWorkbenchWindowStyle: Bool {
        get { self[WorkbenchWindowStyleKey.self] }
        set { self[WorkbenchWindowStyleKey.self] = newValue }
    }
}

struct WorkbenchButtonStyle: ButtonStyle {
    let palette: PixelPalette
    var selected = false
    var prominent = false
    var accented = false
    var card = false
    var quiet = false
    var keyboardFocused = false
    var tint: Color?
    var raisedSelection = false

    func makeBody(configuration: Configuration) -> some View {
        WorkbenchButtonFace(label: configuration.label, palette: palette, selected: selected,
                            prominent: prominent, accented: accented, card: card, quiet: quiet,
                            pressed: configuration.isPressed,
                            keyboardFocused: keyboardFocused, tint: tint, raisedSelection: raisedSelection)
    }
}

private struct WorkbenchButtonChrome: ViewModifier {
    let palette: PixelPalette
    let selected: Bool
    let prominent: Bool
    let accented: Bool
    let card: Bool
    let quiet: Bool
    let tint: Color?
    let raisedSelection: Bool
    @FocusState private var focused: Bool

    private var style: WorkbenchButtonStyle {
        WorkbenchButtonStyle(palette: palette, selected: selected, prominent: prominent, accented: accented,
                            card: card, quiet: quiet, keyboardFocused: focused, tint: tint,
                            raisedSelection: raisedSelection)
    }

    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.buttonStyle(style).focused($focused).focusEffectDisabled(focused)
        } else {
            content.buttonStyle(style).focused($focused)
        }
    }
}

extension View {
    func workbenchButton(palette: PixelPalette, selected: Bool = false, prominent: Bool = false, card: Bool = false,
                         quiet: Bool = false, tint: Color? = nil, accented: Bool = false,
                         raisedSelection: Bool = false) -> some View {
        modifier(WorkbenchButtonChrome(palette: palette, selected: selected, prominent: prominent,
                                       accented: accented, card: card, quiet: quiet, tint: tint,
                                       raisedSelection: raisedSelection))
    }
}

private struct WorkbenchButtonFace<Label: View>: View {
    let label: Label
    let palette: PixelPalette
    let selected: Bool
    let prominent: Bool
    let accented: Bool
    let card: Bool
    let quiet: Bool
    let pressed: Bool
    let keyboardFocused: Bool
    let tint: Color?
    let raisedSelection: Bool
    @Environment(\.usesWorkbenchWindowStyle) private var useWindowTypography
    @Environment(\.warmWorkbenchStyle) private var warmWorkbenchStyle
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @Environment(\.workbenchTheme) private var workbenchTheme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    private var feedback: Bool { enabled && (hovered || pressed || focused || keyboardFocused) }
    private var usesRaisedSelection: Bool { useWindowTypography && card && raisedSelection }
    private var hasSelectionSurface: Bool { usesRaisedSelection && selected && enabled }
    private var verticalOffset: CGFloat { pressed && !reduceMotion ? 1 : 0 }

    private var fill: Color {
        if quiet && !selected && !feedback { return .clear }
        if useWindowTypography && card && !selected && !feedback { return Color(pixelHex: 0xF6F7F6) }
        if !enabled { return prominent ? palette.panelDeep : palette.panelAlt }
        if let tint, prominent { return pressed ? tint.opacity(0.85) : tint }
        if prominent && workbenchTheme != nil {
            return pressed ? palette.accent.opacity(0.86) : palette.accent
        }
        if prominent && colorScheme == .dark { return pressed ? palette.accent.opacity(0.8) : palette.accent }
        if prominent { return Color(pixelHex: pressed ? 0x352619 : 0x493423) }
        return selected || accented || feedback ? palette.panelDeep : palette.panelAlt
    }
    private var foreground: Color {
        if !enabled { return palette.inkSoft }
        guard prominent else { return accented ? palette.accentDeep : palette.ink }
        if workbenchTheme != nil || tint != nil { return Color(pixelHex: 0xFFF9EC) }
        return Color(pixelHex: colorScheme == .dark ? 0x322313 : 0xFFF9EC)
    }
    private var edge: Color {
        guard prominent else { return palette.accentDeep }
        if workbenchTheme != nil { return Color(pixelHex: 0xFFF9EC) }
        return Color(pixelHex: colorScheme == .dark ? 0x4D3019 : 0xF4D39D)
    }

    private var labelFont: Font {
        let weight: Font.Weight = selected || prominent || accented ? .semibold : .medium
        return useWindowTypography ? WorkbenchTypography.body(weight) : .system(size: 12, weight: weight)
    }

    @ViewBuilder var body: some View {
        if warmWorkbenchStyle {
            warmFace
        } else {
            legacyFace
        }
    }

    private var warmFace: some View {
        let pixelState = enabled && (pressed || selected)
        let raised = enabled && selected && card && !pressed
        let skin: Color = if !enabled {
            palette.panelAlt
        } else if prominent {
            tint ?? palette.accent
        } else if pressed || selected {
            card || workbenchTheme != .sand ? palette.panelDeep : Color(pixelHex: 0xEFB373)
        } else if quiet && !hovered {
            .clear
        } else {
            card ? palette.panelAlt : palette.panel
        }
        let shape = pixelState ? AnyShape(WorkbenchSteppedShape(step: card ? 4 : 2))
                               : AnyShape(RoundedRectangle(cornerRadius: card ? 15 : 8))
        let offset: CGFloat = reduceMotion ? 0 : pressed ? 1 : raised ? -2 : 0
        let lightText = prominent && (workbenchTheme != .sand || tint != nil)
        let textColor = enabled ? (lightText ? foreground : palette.ink) : palette.inkSoft
        return label
            .font(pixelState ? PixelFont.font(13) : .system(size: 13, weight: prominent ? .semibold : .medium))
            .environment(\.workbenchPixelLabel, pixelState)
            .foregroundStyle(textColor)
            .padding(.horizontal, card ? 0 : quiet ? 7 : 9)
            .padding(.vertical, card ? 0 : 6)
            .background {
                shape.fill(skin).shadow(color: palette.shadow.opacity(raised ? 0.22 : quiet ? 0 : 0.10),
                                        radius: raised ? 9 : 5, y: raised ? 5 : 2)
            }
            .overlay {
                WorkbenchCornerPixels(color: palette.accentDeep, active: card ? raised || (enabled && pressed) : enabled && pressed,
                                      persistent: card)
            }
            .overlay {
                if enabled && (focused || keyboardFocused) {
                    shape.stroke(palette.accentDeep, lineWidth: 1.5)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .offset(y: offset)
            .animation(reduceMotion ? nil : .easeOut(duration: pressed ? 0.07 : 0.18), value: offset)
    }

    private var legacyFace: some View {
        label
            .font(labelFont)
            .foregroundStyle(foreground)
            .padding(.horizontal, card ? 0 : useWindowTypography && quiet ? 7 : 9)
            .padding(.vertical, card ? 0 : 6)
            .background {
                if usesRaisedSelection {
                    RoundedRectangle(cornerRadius: 13)
                        .fill(fill)
                        .overlay {
                            if hasSelectionSurface {
                                RoundedRectangle(cornerRadius: 13).fill(
                                    LinearGradient(
                                        stops: [.init(color: .white.opacity(0.44), location: 0),
                                                .init(color: .clear, location: 0.40)],
                                        startPoint: .top, endPoint: .bottom
                                    )
                                )
                            }
                        }
                        .compositingGroup()
                        .shadow(color: Color(pixelHex: 0x425842).opacity(hasSelectionSurface ? 0.16 : 0),
                                radius: 8, y: 4)
                        .shadow(color: Color(pixelHex: 0x567050).opacity(hasSelectionSurface ? 0.13 : 0),
                                radius: 2.5, y: 1.5)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hasSelectionSurface)
                } else if useWindowTypography {
                    RoundedRectangle(cornerRadius: card ? 12 : 8).fill(fill)
                } else {
                    PixelBox(corner: card ? 5 : 3).fill(fill)
                }
            }
            .overlay {
                if usesRaisedSelection ? enabled && (focused || keyboardFocused) : feedback || (enabled && selected) {
                    if useWindowTypography && !(focused || keyboardFocused || pressed) {
                        RoundedRectangle(cornerRadius: card ? 12 : 8)
                            .strokeBorder(feedback ? edge : palette.border, lineWidth: 1)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    } else {
                        PixelBox(corner: card ? 5 : 3, inset: 1)
                            .stroke(feedback ? edge : palette.border, lineWidth: focused || keyboardFocused || pressed ? 2 : 1)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active: hovered = true
                case .ended: hovered = false
                }
            }
            .offset(y: verticalOffset)
            .animation(usesRaisedSelection && !reduceMotion ? .easeOut(duration: 0.14) : nil,
                       value: verticalOffset)
    }
}

struct WorkbenchPreviewDither: View {
    let colors: (light: Color, deep: Color)

    private static let bayer = [
        [0, 48, 12, 60, 3, 51, 15, 63], [32, 16, 44, 28, 35, 19, 47, 31],
        [8, 56, 4, 52, 11, 59, 7, 55], [40, 24, 36, 20, 43, 27, 39, 23],
        [2, 50, 14, 62, 1, 49, 13, 61], [34, 18, 46, 30, 33, 17, 45, 29],
        [10, 58, 6, 54, 9, 57, 5, 53], [42, 26, 38, 22, 41, 25, 37, 21]
    ]

    var body: some View {
        Canvas { context, size in
            var light = Path()
            var deep = Path()
            for (row, y) in stride(from: CGFloat(1), to: size.height - 2, by: 3).enumerated() {
                let v = y / size.height
                let verticalFade = smooth(1, 33, min(y, size.height - y - 2))
                for (column, x) in stride(from: CGFloat(1), to: size.width - 2, by: 3).enumerated() {
                    let u = x / size.width
                    let horizontalFade = smooth(2, 37, min(x, size.width - x - 2))
                    let dx = (u - 0.50) / 0.34
                    let dy = (v - 0.61) / 0.40
                    let lobe = exp(-(dx * dx + dy * dy))
                    let density = horizontalFade * verticalFade * (0.035 + 0.44 * lobe + 0.055 * v)
                    let order = (CGFloat(Self.bayer[row % 8][column % 8]) + 0.5) / 64
                    let hash = (UInt32(row + 91) &* 668265263) ^ (UInt32(column + 17) &* 374761393)
                    let variation = CGFloat((hash ^ (hash >> 13)) % 1024) / 1024
                    guard order * 0.77 + variation * 0.23 < density else { continue }
                    let dot = CGRect(x: x, y: y, width: 2, height: 2)
                    let shade = CGFloat(Self.bayer[(row + 3) % 8][(column + 5) % 8]) / 64
                    if shade < 0.12 + 0.49 * smooth(0.25, 0.93, v) * lobe {
                        deep.addRect(dot)
                    } else {
                        light.addRect(dot)
                    }
                }
            }
            context.fill(light, with: .color(colors.light))
            context.fill(deep, with: .color(colors.deep))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func smooth(_ start: CGFloat, _ end: CGFloat, _ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, (value - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }
}

struct PixelButtonStyle: ButtonStyle {
    @Environment(\.workbenchChrome) private var workbenchChrome
    let palette: PixelPalette
    var prominent = false

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if workbenchChrome {
            WorkbenchButtonStyle(palette: palette, prominent: prominent).makeBody(configuration: configuration)
        } else {
            pixelBody(configuration: configuration)
        }
    }

    private func pixelBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(PixelFont.font(12))
            .foregroundStyle(palette.ink)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PixelBox(corner: 3).fill(prominent ? palette.accent : palette.panelAlt))
            .overlay(PixelBox(corner: 3).stroke(palette.border, lineWidth: 2))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(prominent ? Color.white.opacity(0.35) : Color.white.opacity(0.28))
                    .frame(height: 1)
                    .padding(.horizontal, 3)
                    .padding(.top, 2)
            }
            .background(PixelBox(corner: 3).fill(palette.shadow).offset(x: 2, y: 2))
            .offset(x: pressed ? 1 : 0, y: pressed ? 1 : 0)
            .contentShape(Rectangle())
    }
}

struct PixelTabStyle: ButtonStyle {
    @Environment(\.workbenchChrome) private var workbenchChrome
    let palette: PixelPalette
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        Group {
            if workbenchChrome {
                WorkbenchButtonStyle(palette: palette, selected: selected).makeBody(configuration: configuration)
            } else {
                pixelBody(configuration: configuration)
            }
        }
    }

    private func pixelBody(configuration: Configuration) -> some View {
        configuration.label
            .font(PixelFont.font(12))
            .foregroundStyle(palette.ink)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 5)
            .padding(.vertical, 5)
            .background(PixelBox(corner: 2).fill(selected ? palette.accent : palette.panelAlt))
            .overlay(PixelBox(corner: 2).stroke(palette.border, lineWidth: 2))
            .overlay(alignment: .bottom) {
                if !selected {
                    Rectangle().fill(palette.shadow.opacity(0.35)).frame(height: 1)
                }
            }
            .offset(y: configuration.isPressed ? 1 : 0)
            .contentShape(Rectangle())
    }
}

// MARK: - Toggle

struct PixelToggleStyle: ToggleStyle {
    @Environment(\.workbenchChrome) private var workbenchChrome
    let palette: PixelPalette

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if workbenchChrome {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.checkbox)
                .font(.system(size: 12))
        } else {
            pixelBody(configuration: configuration)
        }
    }

    private func pixelBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    PixelBox(corner: 2).fill(palette.panelAlt)
                    PixelBox(corner: 2).stroke(palette.border, lineWidth: 2)
                    if configuration.isOn {
                        PixelGlyph(kind: .check, color: palette.green, size: 10)
                    }
                }
                .frame(width: 14, height: 14)

                configuration.label
                    .font(PixelFont.font(12))
                    .foregroundStyle(palette.ink)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Slider

struct PixelSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let palette: PixelPalette

    private var span: Double { max(range.upperBound - range.lowerBound, 0.0001) }

    /// Dragging is continuous: the track maps the pointer straight to the range
    /// and only rounds to whole units, so the thumb follows the mouse instead of
    /// jumping between steps. `step` stays for keyboard and VoiceOver.
    private func apply(_ x: CGFloat, width: CGFloat) {
        let fraction = min(max(x / max(width, 1), 0), 1)
        let raw = range.lowerBound + Double(fraction) * span
        value = min(max(raw.rounded(), range.lowerBound), range.upperBound)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let progress = (value - range.lowerBound) / span
            let thumbX = min(max(CGFloat(progress) * width, 0), width)
            ZStack(alignment: .leading) {
                PixelBox(corner: 2).fill(palette.panelDeep).frame(height: 6)
                PixelBox(corner: 2).fill(palette.accent).frame(width: thumbX, height: 6)
                PixelBox(corner: 2)
                    .fill(palette.panel)
                    .overlay(PixelBox(corner: 2).stroke(palette.border, lineWidth: 2))
                    .frame(width: 10, height: 14)
                    .offset(x: thumbX - 5)
            }
            .frame(width: width, height: 20)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { gesture in
                    apply(gesture.location.x, width: width)
                }
            )
            .accessibilityValue("\(Int(value))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: value = min(value + step, range.upperBound)
                case .decrement: value = max(value - step, range.lowerBound)
                @unknown default: break
                }
            }
        }
        .frame(height: 20)
    }
}

// MARK: - Window drag

/// Draggable strip for the workbench header. The window itself no longer enables
/// `isMovableByWindowBackground`, because that setting takes mouse drags away
/// from SwiftUI gestures and made the custom slider impossible to drag.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

// MARK: - Select

struct PixelSelect: View {
    @Environment(\.usesWorkbenchWindowStyle) private var windowStyle
    let options: [(id: String, name: String)]
    @Binding var selection: String
    let palette: PixelPalette
    var placeholder: String?

    private var currentName: String {
        options.first { $0.id == selection }?.name ?? placeholder ?? selection
    }

    var body: some View {
        Menu {
            ForEach(options.indices, id: \.self) { index in
                Button(options[index].name) { selection = options[index].id }
            }
        } label: {
            HStack(spacing: 4) {
                Text(currentName)
                    .font(windowStyle ? WorkbenchTypography.body(.medium) : PixelFont.font(12))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                PixelGlyph(kind: .chevron, color: palette.inkSoft, size: 10)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(PixelButtonStyle(palette: palette))
        .menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Field

struct PixelTextField: View {
    @Environment(\.workbenchChrome) private var workbenchChrome
    @Environment(\.usesWorkbenchWindowStyle) private var useWindowTypography
    @FocusState private var localFocus: Bool
    @Binding var text: String
    let placeholder: String
    let palette: PixelPalette
    var focus: FocusState<Bool>.Binding? = nil

    var body: some View {
        let fieldFocus = focus ?? $localFocus
        let focused = fieldFocus.wrappedValue
        TextField(placeholder, text: $text)
            .focused(fieldFocus)
            .textFieldStyle(.plain)
            .font(useWindowTypography ? WorkbenchTypography.body() : PixelFont.font(12))
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                if useWindowTypography {
                    Color.clear.workbenchCardField(palette: palette, focused: focused)
                } else {
                    PixelBox(corner: 2).fill(palette.panelAlt)
                        .overlay {
                            PixelBox(corner: 2, inset: workbenchChrome ? 0.5 : 0)
                                .stroke(workbenchChrome && focused ? palette.accentDeep : palette.border,
                                        lineWidth: workbenchChrome && !focused ? 1 : 2)
                        }
                        .allowsHitTesting(false)
                }
            }
    }
}
