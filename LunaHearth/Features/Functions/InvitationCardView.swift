import SwiftUI
import UIKit

/// Colours for one palette. Cards are pictures, so they use fixed colours, not light/dark mode.
struct InvitationColors {
    let background: Color
    let ink: Color
    let text: Color
    let soft: Color
    /// The strongest colour of the palette, for modern designs on a light background.
    var accent: Color {
        switch palette {
        case .maroonGold, .peacock, .royalPurple, .emerald, .midnight: background
        case .turmericGreen, .ivory, .rose, .saffron: ink
        }
    }
    private let palette: InvitePalette

    /// The colours for a card: the palette itself, or the light "Clean" look with the palette as accent.
    static func forCard(_ payload: InvitationPayload) -> InvitationColors {
        let colors = InvitationColors(payload.palette)
        guard payload.style.usesLightCard else { return colors }
        let dark = Color(red: 0.11, green: 0.11, blue: 0.13)
        return InvitationColors(palette: payload.palette, background: Color(red: 0.985, green: 0.98, blue: 0.97),
                                ink: colors.accent, text: dark, soft: dark.opacity(0.62))
    }

    private init(palette: InvitePalette, background: Color, ink: Color, text: Color, soft: Color) {
        self.palette = palette; self.background = background; self.ink = ink; self.text = text; self.soft = soft
    }

    init(_ palette: InvitePalette) {
        self.palette = palette
        switch palette {
        case .maroonGold:
            background = Color(red: 0.42, green: 0.08, blue: 0.14); ink = Color(red: 0.91, green: 0.76, blue: 0.35)
            text = Color(red: 0.99, green: 0.95, blue: 0.86); soft = Color(red: 0.99, green: 0.95, blue: 0.86).opacity(0.8)
        case .turmericGreen:
            background = Color(red: 0.99, green: 0.86, blue: 0.36); ink = Color(red: 0.12, green: 0.36, blue: 0.23)
            text = Color(red: 0.16, green: 0.13, blue: 0.05); soft = Color(red: 0.16, green: 0.13, blue: 0.05).opacity(0.75)
        case .peacock:
            background = Color(red: 0.06, green: 0.30, blue: 0.36); ink = Color(red: 0.88, green: 0.72, blue: 0.30)
            text = Color(red: 0.96, green: 0.97, blue: 0.94); soft = Color(red: 0.96, green: 0.97, blue: 0.94).opacity(0.8)
        case .ivory:
            background = Color(red: 0.98, green: 0.96, blue: 0.90); ink = Color(red: 0.54, green: 0.11, blue: 0.17)
            text = Color(red: 0.20, green: 0.12, blue: 0.10); soft = Color(red: 0.20, green: 0.12, blue: 0.10).opacity(0.72)
        case .rose:
            background = Color(red: 0.99, green: 0.90, blue: 0.91); ink = Color(red: 0.66, green: 0.17, blue: 0.36)
            text = Color(red: 0.24, green: 0.09, blue: 0.14); soft = Color(red: 0.24, green: 0.09, blue: 0.14).opacity(0.72)
        case .royalPurple:
            background = Color(red: 0.27, green: 0.12, blue: 0.40); ink = Color(red: 0.93, green: 0.78, blue: 0.42)
            text = Color(red: 0.98, green: 0.95, blue: 0.99); soft = Color(red: 0.98, green: 0.95, blue: 0.99).opacity(0.8)
        case .emerald:
            background = Color(red: 0.03, green: 0.32, blue: 0.24); ink = Color(red: 0.92, green: 0.79, blue: 0.43)
            text = Color(red: 0.95, green: 0.98, blue: 0.94); soft = Color(red: 0.95, green: 0.98, blue: 0.94).opacity(0.8)
        case .midnight:
            background = Color(red: 0.08, green: 0.11, blue: 0.23); ink = Color(red: 0.82, green: 0.85, blue: 0.91)
            text = Color(red: 0.96, green: 0.97, blue: 0.99); soft = Color(red: 0.96, green: 0.97, blue: 0.99).opacity(0.78)
        case .saffron:
            background = Color(red: 1.0, green: 0.70, blue: 0.30); ink = Color(red: 0.47, green: 0.09, blue: 0.10)
            text = Color(red: 0.22, green: 0.08, blue: 0.04); soft = Color(red: 0.22, green: 0.08, blue: 0.04).opacity(0.75)
        }
    }
}

/// The words on a card, worked out once for the front and the details card.
struct InvitationWords {
    let englishHeading: String?
    let message: String

    init(_ payload: InvitationPayload) {
        englishHeading = payload.headline ?? Self.englishHeading(payload)
        if let custom = payload.message { message = custom }
        else if payload.kind == .condolence { message = "We invite you to join us in remembrance." }
        else if payload.kind == .birthday { message = "Please join us for cake, fun and a happy time together." }
        else { message = "With the blessings of our elders, we warmly invite you and your family." }
    }

    static func englishHeading(_ payload: InvitationPayload) -> String {
        switch payload.kind {
        case .condolence: "In loving memory"
        case .other: payload.customKind.map { "\($0) invitation" } ?? "You're invited"
        case .milestoneBirthday: "Birthday celebration"
        case .birthday: "Birthday party"
        default: "\(payload.kind.rawValue) invitation"
        }
    }
}

/// The front of the invitation: heading, name, date, venue and hosts. 360 × 450 points, drawn at 3×.
struct InvitationCardView: View {
    static let size = CGSize(width: 360, height: 450)
    let payload: InvitationPayload
    var photo: UIImage?

    var body: some View {
        if payload.style.isModern { ModernInvitationCard(payload: payload) } else { traditional }
    }

    private var traditional: some View {
        let colors = InvitationColors(payload.palette)
        let words = InvitationWords(payload)
        return ZStack {
            colors.background
            InvitationOrnament(style: payload.style, colors: colors)
            VStack(spacing: 8) {
                if payload.style == .photo, let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: 150, height: 150).clipShape(Circle())
                        .overlay(Circle().stroke(colors.ink, lineWidth: 3))
                        .padding(.bottom, 2)
                }
                if let english = words.englishHeading {
                    Text(english.uppercased()).font(.system(size: 12, weight: .semibold)).kerning(2).foregroundStyle(colors.ink)
                }
                Text(payload.name).font(.system(size: 28, weight: .bold, design: .serif)).foregroundStyle(colors.text)
                    .minimumScaleFactor(0.6).lineLimit(2)
                Text(words.message).font(.system(size: 13, design: .serif)).foregroundStyle(colors.soft)
                    .lineLimit(4).minimumScaleFactor(0.8)
                Rectangle().fill(colors.ink).frame(width: 60, height: 1.5).padding(.vertical, 2)
                Text(InvitationRules.whenText(payload)).font(.system(size: 15, weight: .semibold)).foregroundStyle(colors.text)
                if let venue = payload.venue {
                    Text(venue).font(.system(size: 13)).foregroundStyle(colors.soft).lineLimit(2).minimumScaleFactor(0.8)
                }
                if let hosts = payload.hosts {
                    Text("With love, \(hosts)")
                        .font(.system(size: 13, weight: .medium, design: .serif)).foregroundStyle(colors.text).lineLimit(2)
                }
                if let phone = payload.replyPhone {
                    Text("RSVP \(phone)").font(.system(size: 11, weight: .semibold)).foregroundStyle(colors.ink)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, sidePadding).padding(.top, topPadding).padding(.bottom, bottomPadding)
            if payload.showsAppNote {
                VStack { Spacer(); Text("Made with Nam Illam").font(.system(size: 9, weight: .medium)).foregroundStyle(colors.soft).padding(.bottom, 14) }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.dynamicTypeSize, .large)
    }

    /// Room for each design's decoration, so words never sit on top of it.
    private var topPadding: CGFloat {
        switch payload.style {
        case .thoranam: 62
        case .lotus: 84
        case .mandala: 146
        case .templeArch: 88
        case .marigold: 52
        default: 44
        }
    }
    private var bottomPadding: CGFloat { payload.style == .diya ? 76 : payload.style == .lotus ? 64 : 44 }
    private var sidePadding: CGFloat { payload.style == .marigold ? 58 : payload.style == .paisley ? 52 : 44 }
}

/// Menu, gift wish list, guests and day plan, on a second card. Only parts the family switched on appear.
struct InvitationDetailsCardView: View {
    let payload: InvitationPayload

    static func hasDetails(_ payload: InvitationPayload) -> Bool {
        payload.menu != nil || payload.gifts != nil || payload.guests != nil || payload.dayPlan != nil
    }

    var body: some View {
        let colors = InvitationColors.forCard(payload)
        VStack(alignment: .leading, spacing: 14) {
            Text(payload.name).font(.system(size: 20, weight: .bold, design: .serif)).foregroundStyle(colors.text)
            if let plan = payload.dayPlan {
                part("Day plan", colors) {
                    ForEach(Array(plan.prefix(12).enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(FunctionRules.timeLabel(line.minutes)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                .frame(width: 66, alignment: .leading)
                            Text(line.title).font(.system(size: 12))
                        }.foregroundStyle(colors.text)
                    }
                }
            }
            if let menu = payload.menu { part("Menu", colors) { list(menu, limit: 24, colors) } }
            if let gifts = payload.gifts { part("Gift wish list", colors) { list(gifts, limit: 20, colors) } }
            if let guests = payload.guests {
                part("Who is coming", colors) {
                    let shown = guests.prefix(40).joined(separator: ", ")
                    Text(guests.count > 40 ? "\(shown) and \(guests.count - 40) more" : shown)
                        .font(.system(size: 12)).foregroundStyle(colors.text)
                }
            }
        }
        .padding(28)
        .frame(width: InvitationCardView.size.width, alignment: .leading)
        .background(colors.background)
        .overlay(RoundedRectangle(cornerRadius: 0).inset(by: 10).stroke(colors.ink, lineWidth: payload.style.isModern ? 0 : 1))
        .environment(\.dynamicTypeSize, .large)
    }

    private func part(_ title: String, _ colors: InvitationColors, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased()).font(.system(size: 11, weight: .bold)).kerning(1.5).foregroundStyle(colors.ink)
            content()
        }
    }

    private func list(_ items: [String], limit: Int, _ colors: InvitationColors) -> some View {
        let shown = items.prefix(limit).map { "• \($0)" }.joined(separator: "\n")
        return Text(items.count > limit ? shown + "\n…and \(items.count - limit) more" : shown)
            .font(.system(size: 12)).foregroundStyle(colors.text)
    }
}

/// Code-drawn decoration for each style, so no artwork is bundled.
struct InvitationOrnament: View {
    let style: InviteStyle
    let colors: InvitationColors

    var body: some View {
        Canvas { context, size in
            let ink = GraphicsContext.Shading.color(colors.ink)
            switch style {
            case .kolam:
                border(context, size, ink, inset: 12)
                for y in [28.0, size.height - 28] { kolamBand(context, width: size.width, y: y, ink: ink) }
            case .thoranam:
                border(context, size, ink, inset: 12)
                thoranam(context, width: size.width, ink: ink)
            case .simple:
                border(context, size, ink, inset: 12)
                border(context, size, ink, inset: 18, width: 0.6)
                for corner in corners(size, inset: 18) { diamond(context, at: corner, size: 7, ink: ink) }
            case .photo:
                border(context, size, ink, inset: 14, width: 1)
            case .paisley:
                border(context, size, ink, inset: 12)
                border(context, size, ink, inset: 17, width: 0.6)
                for (index, corner) in corners(size, inset: 36).enumerated() {
                    paisley(context, at: corner, size: 11, angle: .degrees([135, 225, 45, 315][index]), ink: ink)
                }
                for point in [CGPoint(x: size.width / 2, y: 17), CGPoint(x: size.width / 2, y: size.height - 17),
                              CGPoint(x: 17, y: size.height / 2), CGPoint(x: size.width - 17, y: size.height / 2)] {
                    diamond(context, at: point, size: 5, ink: ink)
                }
            case .lotus:
                border(context, size, ink, inset: 12)
                lotus(context, at: CGPoint(x: size.width / 2, y: 64), scale: 1, ink: ink)
                lotus(context, at: CGPoint(x: size.width / 2, y: size.height - 26), scale: 0.55, ink: ink)
            case .diya:
                border(context, size, ink, inset: 12)
                for index in 0..<5 {
                    diya(context, at: CGPoint(x: size.width * (0.18 + 0.16 * CGFloat(index)), y: size.height - 36), ink: ink)
                }
            case .mandala:
                border(context, size, ink, inset: 12)
                mandala(context, center: CGPoint(x: size.width / 2, y: 78), ink: ink)
            case .templeArch:
                templeArch(context, size, ink: ink)
            case .marigold:
                border(context, size, ink, inset: 12)
                for x in [28.0, size.width - 28] { garland(context, x: x, from: 30, to: size.height - 24, ink: ink) }
            case .clean, .bold, .minimal, .split, .arch, .confetti:
                break
            }
        }.allowsHitTesting(false)
    }

    private func border(_ context: GraphicsContext, _ size: CGSize, _ ink: GraphicsContext.Shading, inset: CGFloat, width: CGFloat = 1.5) {
        context.stroke(Path(CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)), with: ink, lineWidth: width)
    }

    private func corners(_ size: CGSize, inset: CGFloat) -> [CGPoint] {
        [CGPoint(x: inset, y: inset), CGPoint(x: size.width - inset, y: inset),
         CGPoint(x: inset, y: size.height - inset), CGPoint(x: size.width - inset, y: size.height - inset)]
    }

    private func diamond(_ context: GraphicsContext, at point: CGPoint, size: CGFloat, ink: GraphicsContext.Shading) {
        var path = Path()
        path.move(to: CGPoint(x: point.x, y: point.y - size)); path.addLine(to: CGPoint(x: point.x + size, y: point.y))
        path.addLine(to: CGPoint(x: point.x, y: point.y + size)); path.addLine(to: CGPoint(x: point.x - size, y: point.y))
        path.closeSubpath()
        context.fill(path, with: ink)
    }

    /// Pulli kolam: a row of dots with a line looping around each one.
    private func kolamBand(_ context: GraphicsContext, width: CGFloat, y: CGFloat, ink: GraphicsContext.Shading) {
        let step: CGFloat = 18, start: CGFloat = 36
        let count = Int((width - start * 2) / step)
        var loop = Path()
        for index in 0...count {
            let x = start + CGFloat(index) * step
            context.fill(Path(ellipseIn: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)), with: ink)
            if index < count {
                let up = index.isMultiple(of: 2) ? -7.0 : 7.0
                if index == 0 { loop.move(to: CGPoint(x: x, y: y + up)) }
                loop.addQuadCurve(to: CGPoint(x: x + step, y: y - up), control: CGPoint(x: x + step / 2, y: y))
            }
        }
        context.stroke(loop, with: ink, lineWidth: 1.2)
    }

    /// Paisley (mango) motif: a teardrop with a curled tip and an open eye.
    private func paisley(_ context: GraphicsContext, at point: CGPoint, size r: CGFloat, angle: Angle, ink: GraphicsContext.Shading) {
        var local = context
        local.translateBy(x: point.x, y: point.y)
        local.rotate(by: angle)
        var drop = Path()
        drop.move(to: CGPoint(x: 0, y: -1.8 * r))
        drop.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: 1.5 * r, y: -1.2 * r), control2: CGPoint(x: 1.3 * r, y: r))
        drop.addCurve(to: CGPoint(x: 0, y: -1.8 * r), control1: CGPoint(x: -1.3 * r, y: r), control2: CGPoint(x: -0.9 * r, y: -0.4 * r))
        local.fill(drop, with: ink)
        local.fill(Path(ellipseIn: CGRect(x: -0.3 * r, y: -0.05 * r, width: 0.6 * r, height: 0.6 * r)), with: .color(colors.background))
        var curl = Path()
        curl.move(to: CGPoint(x: 0, y: -1.8 * r))
        curl.addQuadCurve(to: CGPoint(x: -0.6 * r, y: -2.3 * r), control: CGPoint(x: 0.2 * r, y: -2.6 * r))
        local.stroke(curl, with: ink, lineWidth: 1.2)
    }

    /// A lotus of five petals opening upwards from a base line.
    private func lotus(_ context: GraphicsContext, at base: CGPoint, scale: CGFloat, ink: GraphicsContext.Shading) {
        for (index, degrees) in [-64.0, -32, 0, 32, 64].enumerated() {
            var local = context
            local.translateBy(x: base.x, y: base.y)
            local.rotate(by: .degrees(degrees))
            let height = (index == 2 ? 40 : 32) * scale, width = 11 * scale
            var petal = Path()
            petal.move(to: .zero)
            petal.addQuadCurve(to: CGPoint(x: 0, y: -height), control: CGPoint(x: -width, y: -height * 0.5))
            petal.addQuadCurve(to: .zero, control: CGPoint(x: width, y: -height * 0.5))
            if index.isMultiple(of: 2) { local.fill(petal, with: ink) } else { local.stroke(petal, with: ink, lineWidth: 1.2) }
        }
        var line = Path()
        line.move(to: CGPoint(x: base.x - 70 * scale, y: base.y + 4)); line.addLine(to: CGPoint(x: base.x + 70 * scale, y: base.y + 4))
        context.stroke(line, with: ink, lineWidth: 1)
        for side in [-1.0, 1.0] {
            context.fill(Path(ellipseIn: CGRect(x: base.x + side * 76 * scale - 2, y: base.y + 2, width: 4, height: 4)), with: ink)
        }
    }

    /// A clay lamp with its flame and a soft glow.
    private func diya(_ context: GraphicsContext, at point: CGPoint, ink: GraphicsContext.Shading) {
        context.fill(Path(ellipseIn: CGRect(x: point.x - 11, y: point.y - 30, width: 22, height: 22)), with: ink)
        context.fill(Path(ellipseIn: CGRect(x: point.x - 9, y: point.y - 28, width: 18, height: 18)), with: .color(colors.background.opacity(0.75)))
        var flame = Path()
        flame.move(to: CGPoint(x: point.x, y: point.y - 26))
        flame.addQuadCurve(to: CGPoint(x: point.x, y: point.y - 6), control: CGPoint(x: point.x + 8, y: point.y - 10))
        flame.addQuadCurve(to: CGPoint(x: point.x, y: point.y - 26), control: CGPoint(x: point.x - 8, y: point.y - 10))
        context.fill(flame, with: ink)
        var bowl = Path()
        bowl.move(to: CGPoint(x: point.x - 18, y: point.y - 4))
        bowl.addQuadCurve(to: CGPoint(x: point.x + 18, y: point.y - 4), control: CGPoint(x: point.x, y: point.y + 18))
        bowl.addLine(to: CGPoint(x: point.x + 22, y: point.y - 7))
        bowl.closeSubpath()
        context.fill(bowl, with: ink)
    }

    /// A small mandala inside the top of the frame: rings, a ring of petals and a ring of dots.
    private func mandala(_ context: GraphicsContext, center: CGPoint, ink: GraphicsContext.Shading) {
        var context = context
        context.translateBy(x: center.x, y: center.y); context.scaleBy(x: 0.56, y: 0.56)
        let center = CGPoint.zero
        for radius in [30.0, 52, 86] {
            context.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                           with: ink, lineWidth: radius == 86 ? 1.4 : 2)
        }
        for index in 0..<24 {
            var local = context
            local.translateBy(x: center.x, y: center.y)
            local.rotate(by: .degrees(Double(index) * 15))
            var petal = Path()
            petal.move(to: CGPoint(x: 0, y: 52))
            petal.addQuadCurve(to: CGPoint(x: 0, y: 82), control: CGPoint(x: 7, y: 67))
            petal.addQuadCurve(to: CGPoint(x: 0, y: 52), control: CGPoint(x: -7, y: 67))
            if index.isMultiple(of: 2) { local.fill(petal, with: ink) } else { local.stroke(petal, with: ink, lineWidth: 1.6) }
            local.fill(Path(ellipseIn: CGRect(x: -1.8, y: 94, width: 3.6, height: 3.6)), with: ink)
            local.fill(Path(ellipseIn: CGRect(x: -2.5, y: 38, width: 5, height: 5)), with: ink)
        }
    }

    /// A temple doorway with a pointed arch and a small finial.
    private func templeArch(_ context: GraphicsContext, _ size: CGSize, ink: GraphicsContext.Shading) {
        for (inset, width) in [(16.0, 1.6), (23.0, 0.7)] {
            var arch = Path()
            arch.move(to: CGPoint(x: inset, y: size.height - inset))
            arch.addLine(to: CGPoint(x: inset, y: 120))
            arch.addQuadCurve(to: CGPoint(x: size.width / 2, y: 30 + inset), control: CGPoint(x: inset + 6, y: 40 + inset))
            arch.addQuadCurve(to: CGPoint(x: size.width - inset, y: 120), control: CGPoint(x: size.width - inset - 6, y: 40 + inset))
            arch.addLine(to: CGPoint(x: size.width - inset, y: size.height - inset))
            arch.closeSubpath()
            context.stroke(arch, with: ink, lineWidth: width)
        }
        diamond(context, at: CGPoint(x: size.width / 2, y: 30), size: 7, ink: ink)
        context.fill(Path(ellipseIn: CGRect(x: size.width / 2 - 2.5, y: 17, width: 5, height: 5)), with: ink)
    }

    /// A string of marigolds with a leaf now and then, hanging down one side.
    private func garland(_ context: GraphicsContext, x: CGFloat, from top: CGFloat, to bottom: CGFloat, ink: GraphicsContext.Shading) {
        var string = Path()
        string.move(to: CGPoint(x: x, y: top)); string.addLine(to: CGPoint(x: x, y: bottom))
        context.stroke(string, with: ink, lineWidth: 0.8)
        var y = top
        var index = 0
        while y <= bottom {
            if index % 4 == 3 {
                var leaf = Path()
                leaf.move(to: CGPoint(x: x, y: y - 6))
                leaf.addQuadCurve(to: CGPoint(x: x, y: y + 6), control: CGPoint(x: x + 9, y: y))
                leaf.addQuadCurve(to: CGPoint(x: x, y: y - 6), control: CGPoint(x: x - 9, y: y))
                context.fill(leaf, with: ink)
            } else {
                context.fill(Path(ellipseIn: CGRect(x: x - 6, y: y - 6, width: 12, height: 12)), with: ink)
                context.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)), with: .color(colors.background.opacity(0.7)))
            }
            y += 15; index += 1
        }
        context.fill(Path(ellipseIn: CGRect(x: x - 3, y: bottom + 2, width: 6, height: 10)), with: ink)
    }

    /// Mango-leaf thoranam with marigolds hanging from a string across the top.
    private func thoranam(_ context: GraphicsContext, width: CGFloat, ink: GraphicsContext.Shading) {
        var string = Path()
        string.move(to: CGPoint(x: 12, y: 22))
        string.addQuadCurve(to: CGPoint(x: width - 12, y: 22), control: CGPoint(x: width / 2, y: 34))
        context.stroke(string, with: ink, lineWidth: 1.2)
        let leaves = 11
        for index in 0..<leaves {
            let t = (CGFloat(index) + 0.5) / CGFloat(leaves)
            let x = 12 + (width - 24) * t
            let y = 22 + 24 * t * (1 - t)
            var leaf = Path()
            leaf.move(to: CGPoint(x: x, y: y))
            leaf.addQuadCurve(to: CGPoint(x: x, y: y + 26), control: CGPoint(x: x - 8, y: y + 12))
            leaf.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x + 8, y: y + 12))
            if index.isMultiple(of: 2) { context.fill(leaf, with: ink) } else {
                context.fill(Path(ellipseIn: CGRect(x: x - 5, y: y + 3, width: 10, height: 10)), with: ink)
                context.fill(Path(ellipseIn: CGRect(x: x - 4, y: y + 13, width: 8, height: 8)), with: ink)
            }
        }
    }
}

/// Modern designs: clean sans-serif type with the date as the hero. "Clean", "Minimal", "Arch" and
/// "Confetti" sit on a light background with the palette as accent; "Bold" fills the card with the
/// palette; "Split" puts the name on a band of colour above a light half.
struct ModernInvitationCard: View {
    let payload: InvitationPayload

    private var date: Date? { ShoppingEntryRules.date(for: payload.day) }
    private var kicker: String { InvitationWords(payload).englishHeading ?? "" }
    private var palette: InvitationColors { InvitationColors(payload.palette) }
    private static let paper = Color(red: 0.985, green: 0.98, blue: 0.97)
    private static let dark = Color(red: 0.11, green: 0.11, blue: 0.13)

    var body: some View {
        Group {
            switch payload.style {
            case .bold: classic(bold: true)
            case .minimal: minimal
            case .split: split
            case .arch: arch
            case .confetti: classic(bold: false, confetti: true)
            default: classic(bold: false)
            }
        }
        .frame(width: InvitationCardView.size.width, height: InvitationCardView.size.height)
        .clipped()
        .environment(\.dynamicTypeSize, .large)
    }

    // MARK: Clean, Bold and Confetti

    private func classic(bold: Bool, confetti: Bool = false) -> some View {
        let colors = palette
        let background = bold ? colors.background : Self.paper
        let accent = bold ? colors.ink : colors.accent
        let text = bold ? colors.text : Self.dark
        let soft = bold ? colors.soft : Self.dark.opacity(0.62)
        return ZStack(alignment: .topLeading) {
            background
            Canvas { context, size in
                if bold {
                    let center = CGPoint(x: size.width / 2, y: -30)
                    context.fill(Path(ellipseIn: CGRect(x: center.x - 230, y: center.y - 230, width: 460, height: 460)),
                                 with: .color(accent.opacity(0.16)))
                    context.stroke(Path(ellipseIn: CGRect(x: center.x - 250, y: center.y - 250, width: 500, height: 500)),
                                   with: .color(accent.opacity(0.5)), lineWidth: 1)
                } else if confetti {
                    Self.confetti(context, size: size, colors: [accent, colors.ink, colors.background, accent.opacity(0.45)])
                } else {
                    context.fill(Path(ellipseIn: CGRect(x: size.width - 110, y: -50, width: 170, height: 170)), with: .color(accent.opacity(0.10)))
                    context.fill(Path(ellipseIn: CGRect(x: size.width - 64, y: 52, width: 14, height: 14)), with: .color(accent))
                    context.fill(Path(CGRect(x: 0, y: 0, width: 6, height: size.height)), with: .color(accent))
                }
            }.allowsHitTesting(false)
            VStack(alignment: bold ? .center : .leading, spacing: 0) {
                Text(kicker.uppercased()).font(.system(size: 11, weight: .semibold)).kerning(2.5).foregroundStyle(accent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(payload.name).font(.system(size: 32, weight: .heavy, design: confetti ? .rounded : .default)).foregroundStyle(text)
                    .lineLimit(3).minimumScaleFactor(0.55).padding(.top, bold ? 12 : 16)
                Text(InvitationWords(payload).message).font(.system(size: 13)).foregroundStyle(soft)
                    .lineLimit(3).minimumScaleFactor(0.8).padding(.top, 8)
                Spacer(minLength: 12)
                dateBlock(accent: accent, text: text, soft: soft)
                Rectangle().fill(accent).frame(width: 36, height: 2).padding(.vertical, 12)
                details(text: text, soft: soft, accent: accent)
            }
            .multilineTextAlignment(bold ? .center : .leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: bold ? .top : .topLeading)
            .padding(.horizontal, bold ? 34 : 36).padding(.top, bold ? 48 : (confetti ? 56 : 40)).padding(.bottom, confetti ? 44 : 34)
        }
    }

    // MARK: Minimal

    private var minimal: some View {
        let accent = palette.accent
        return ZStack {
            Self.paper
            Rectangle().inset(by: 16).stroke(accent.opacity(0.35), lineWidth: 0.8)
            VStack(spacing: 0) {
                Text(kicker.uppercased()).font(.system(size: 10, weight: .medium)).kerning(4).foregroundStyle(accent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(payload.name).font(.system(size: 34, weight: .ultraLight)).foregroundStyle(Self.dark)
                    .lineLimit(3).minimumScaleFactor(0.55).padding(.top, 18)
                Rectangle().fill(accent).frame(width: 24, height: 1).padding(.vertical, 18)
                if let date {
                    Text(date.formatted(.dateTime.day().month(.wide).year()).uppercased()).font(.system(size: 13, weight: .regular))
                        .kerning(3).foregroundStyle(Self.dark)
                    let time = payload.startMinutes.map { " · \(FunctionRules.timeLabel($0))" } ?? ""
                    Text(date.formatted(.dateTime.weekday(.wide)) + time).font(.system(size: 12, weight: .light))
                        .foregroundStyle(Self.dark.opacity(0.6)).padding(.top, 4)
                } else {
                    Text(InvitationRules.whenText(payload)).font(.system(size: 13)).foregroundStyle(Self.dark)
                }
                Text(InvitationWords(payload).message).font(.system(size: 12, weight: .light)).foregroundStyle(Self.dark.opacity(0.6))
                    .lineLimit(3).minimumScaleFactor(0.8).padding(.top, 18)
                details(text: Self.dark, soft: Self.dark.opacity(0.6), accent: accent).padding(.top, 14)
            }
            .multilineTextAlignment(.center).padding(.horizontal, 46)
        }
    }

    // MARK: Split

    private var split: some View {
        let colors = palette
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text(kicker.uppercased()).font(.system(size: 11, weight: .semibold)).kerning(2.5).foregroundStyle(colors.ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(payload.name).font(.system(size: 30, weight: .heavy)).foregroundStyle(colors.text)
                    .lineLimit(3).minimumScaleFactor(0.55)
                Text(InvitationWords(payload).message).font(.system(size: 12)).foregroundStyle(colors.soft)
                    .lineLimit(3).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 32).padding(.vertical, 28)
            .frame(maxWidth: .infinity, minHeight: 200, alignment: .bottomLeading)
            .background(colors.background)
            VStack(alignment: .leading, spacing: 0) {
                dateBlock(accent: colors.accent, text: Self.dark, soft: Self.dark.opacity(0.62))
                Rectangle().fill(colors.accent).frame(width: 36, height: 2).padding(.vertical, 12)
                details(text: Self.dark, soft: Self.dark.opacity(0.62), accent: colors.accent)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Self.paper)
        }.multilineTextAlignment(.leading)
    }

    // MARK: Arch

    private var arch: some View {
        let accent = palette.accent
        return ZStack {
            Self.paper
            Canvas { context, size in
                for (inset, fill) in [(30.0, true), (38.0, false)] {
                    let rect = CGRect(x: inset, y: inset, width: size.width - inset * 2, height: size.height - inset * 2)
                    let radius = rect.width / 2
                    var shape = Path()
                    shape.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                    shape.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
                    shape.addArc(center: CGPoint(x: rect.midX, y: rect.minY + radius), radius: radius,
                                 startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    shape.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                    shape.closeSubpath()
                    if fill { context.fill(shape, with: .color(accent.opacity(0.08))) }
                    context.stroke(shape, with: .color(accent.opacity(fill ? 0.9 : 0.4)), lineWidth: fill ? 1.4 : 0.7)
                }
                context.fill(Path(ellipseIn: CGRect(x: size.width / 2 - 4, y: 60, width: 8, height: 8)), with: .color(accent))
            }.allowsHitTesting(false)
            VStack(spacing: 0) {
                Text(kicker.uppercased()).font(.system(size: 10, weight: .semibold)).kerning(3).foregroundStyle(accent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(payload.name).font(.system(size: 28, weight: .bold, design: .serif)).foregroundStyle(Self.dark)
                    .lineLimit(3).minimumScaleFactor(0.55).padding(.top, 12)
                Text(InvitationWords(payload).message).font(.system(size: 12)).foregroundStyle(Self.dark.opacity(0.62))
                    .lineLimit(3).minimumScaleFactor(0.8).padding(.top, 8)
                Rectangle().fill(accent).frame(width: 30, height: 1.5).padding(.vertical, 14)
                Text(InvitationRules.whenText(payload)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Self.dark)
                    .lineLimit(2).minimumScaleFactor(0.8)
                details(text: Self.dark, soft: Self.dark.opacity(0.62), accent: accent).padding(.top, 8)
            }
            .multilineTextAlignment(.center).padding(.horizontal, 58).padding(.top, 84).padding(.bottom, 44)
        }
    }

    // MARK: Pieces

    @ViewBuilder private func details(text: Color, soft: Color, accent: Color) -> some View {
        if let venue = payload.venue {
            Text(venue).font(.system(size: 13, weight: .medium)).foregroundStyle(text).lineLimit(2).minimumScaleFactor(0.8)
        }
        if let hosts = payload.hosts {
            Text("Hosted by \(hosts)").font(.system(size: 12)).foregroundStyle(soft).lineLimit(2).padding(.top, 3)
        }
        if let phone = payload.replyPhone {
            Text("RSVP \(phone)").font(.system(size: 11, weight: .semibold)).foregroundStyle(accent).padding(.top, 6)
        }
    }

    /// Scattered dots, dashes and rings in fixed places, so every card looks the same each time it is drawn.
    private static func confetti(_ context: GraphicsContext, size: CGSize, colors: [Color]) {
        let pieces: [(x: CGFloat, y: CGFloat, kind: Int, angle: Double)] = [
            (0.62, 0.05, 0, 0), (0.78, 0.09, 1, 30), (0.9, 0.04, 2, 0), (0.7, 0.16, 2, 0), (0.86, 0.19, 1, -40),
            (0.95, 0.13, 0, 0), (0.55, 0.11, 1, 70), (0.08, 0.04, 0, 0), (0.2, 0.07, 1, -20), (0.38, 0.04, 2, 0),
            (0.92, 0.32, 0, 0), (0.83, 0.42, 1, 15), (0.06, 0.93, 1, 50), (0.16, 0.97, 0, 0), (0.88, 0.95, 2, 0),
            (0.74, 0.9, 1, -60), (0.95, 0.86, 0, 0), (0.3, 0.95, 2, 0),
        ]
        for (index, piece) in pieces.enumerated() {
            let color = GraphicsContext.Shading.color(colors[index % colors.count])
            let point = CGPoint(x: piece.x * size.width, y: piece.y * size.height)
            switch piece.kind {
            case 0: context.fill(Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)), with: color)
            case 1:
                var local = context
                local.translateBy(x: point.x, y: point.y); local.rotate(by: .degrees(piece.angle))
                local.fill(Path(roundedRect: CGRect(x: -8, y: -2, width: 16, height: 4), cornerRadius: 2), with: color)
            default:
                context.stroke(Path(ellipseIn: CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12)), with: color, lineWidth: 2)
            }
        }
    }

    @ViewBuilder private func dateBlock(accent: Color, text: Color, soft: Color) -> some View {
        if let date {
            HStack(alignment: .center, spacing: 12) {
                Text(date.formatted(.dateTime.day())).font(.system(size: 58, weight: .heavy)).monospacedDigit().foregroundStyle(accent)
                Rectangle().fill(accent.opacity(0.5)).frame(width: 1.5, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(date.formatted(.dateTime.month(.wide).year()).uppercased()).font(.system(size: 13, weight: .bold)).kerning(1.2)
                        .foregroundStyle(text)
                    let time = payload.startMinutes.map { " · \(FunctionRules.timeLabel($0))" } ?? ""
                    Text(date.formatted(.dateTime.weekday(.wide)) + time).font(.system(size: 12)).foregroundStyle(soft)
                }.multilineTextAlignment(.leading)
            }
        } else {
            Text(InvitationRules.whenText(payload)).font(.system(size: 15, weight: .semibold)).foregroundStyle(text)
        }
    }
}

/// Turns the designs into JPEGs for the message.
@MainActor enum InvitationRenderer {
    /// The family's own flyer goes as it is; otherwise the chosen design is drawn.
    static func front(_ payload: InvitationPayload) -> Data? {
        if payload.ownFlyer, let flyer = payload.flyer { return flyer }
        let renderer = ImageRenderer(content: InvitationCardView(payload: payload, photo: photo(payload)))
        renderer.scale = 3
        return renderer.uiImage?.jpegData(compressionQuality: 0.85)
    }

    static func photo(_ payload: InvitationPayload) -> UIImage? {
        payload.style == .photo ? payload.flyer.flatMap(UIImage.init(data:)) : nil
    }

    static func details(_ payload: InvitationPayload) -> Data? {
        guard InvitationDetailsCardView.hasDetails(payload) else { return nil }
        let renderer = ImageRenderer(content: InvitationDetailsCardView(payload: payload))
        renderer.scale = 3
        return renderer.uiImage?.jpegData(compressionQuality: 0.85)
    }

}
