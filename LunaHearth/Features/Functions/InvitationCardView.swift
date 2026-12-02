import SwiftUI
import UIKit

/// Colours for one palette. Cards are pictures, so they use fixed colours, not light/dark mode.
struct InvitationColors {
    let background: Color
    let ink: Color
    let text: Color
    let soft: Color

    init(_ palette: InvitePalette) {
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
        }
    }
}

/// The words on a card, worked out once for the front and the details card.
struct InvitationWords {
    let tamilHeading: String?
    let englishHeading: String?
    let message: String

    init(_ payload: InvitationPayload) {
        let english = payload.headline ?? Self.englishHeading(payload)
        switch payload.language {
        case .english: tamilHeading = nil; englishHeading = english
        case .tamil: tamilHeading = payload.headline ?? payload.kind.tamilHeading; englishHeading = nil
        case .both: tamilHeading = payload.kind.tamilHeading; englishHeading = english
        }
        if let custom = payload.message { message = custom }
        else if payload.kind == .condolence {
            message = payload.language == .tamil ? "அன்னாரின் நினைவாக நடைபெறும் நிகழ்வில் கலந்துகொள்ள அழைக்கிறோம்."
                : "We invite you to join us in remembrance."
        } else {
            switch payload.language {
            case .english: message = "With the blessings of our elders, we warmly invite you and your family."
            case .tamil: message = "பெரியோர்களின் ஆசியுடன் தங்களை குடும்பத்துடன் அன்புடன் அழைக்கிறோம்."
            case .both: message = "அன்புடன் அழைக்கிறோம்\nWe warmly invite you and your family."
            }
        }
    }

    static func englishHeading(_ payload: InvitationPayload) -> String {
        switch payload.kind {
        case .condolence: "In loving memory"
        case .other: payload.customKind.map { "\($0) invitation" } ?? "You're invited"
        case .milestoneBirthday: "Birthday celebration"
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
        let colors = InvitationColors(payload.palette)
        let words = InvitationWords(payload)
        ZStack {
            colors.background
            InvitationOrnament(style: payload.style, colors: colors)
            VStack(spacing: 8) {
                if payload.style == .photo, let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: 150, height: 150).clipShape(Circle())
                        .overlay(Circle().stroke(colors.ink, lineWidth: 3))
                        .padding(.bottom, 2)
                }
                if let tamil = words.tamilHeading {
                    Text(tamil).font(.system(size: 19, weight: .bold)).foregroundStyle(colors.ink)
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
                    Text(payload.language == .tamil ? "அன்புடன், \(hosts)" : "With love, \(hosts)")
                        .font(.system(size: 13, weight: .medium, design: .serif)).foregroundStyle(colors.text).lineLimit(2)
                }
                if let phone = payload.replyPhone {
                    Text("RSVP \(phone)").font(.system(size: 11, weight: .semibold)).foregroundStyle(colors.ink)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 44).padding(.top, payload.style == .thoranam ? 62 : 44).padding(.bottom, 44)
            if payload.showsAppNote {
                VStack { Spacer(); Text("Made with Nam Illam").font(.system(size: 9, weight: .medium)).foregroundStyle(colors.soft).padding(.bottom, 14) }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.dynamicTypeSize, .large)
    }
}

/// Menu, gift wish list, guests and day plan, on a second card. Only parts the family switched on appear.
struct InvitationDetailsCardView: View {
    let payload: InvitationPayload

    static func hasDetails(_ payload: InvitationPayload) -> Bool {
        payload.menu != nil || payload.gifts != nil || payload.guests != nil || payload.dayPlan != nil
    }

    var body: some View {
        let colors = InvitationColors(payload.palette)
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
        .overlay(RoundedRectangle(cornerRadius: 0).inset(by: 10).stroke(colors.ink, lineWidth: 1))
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
