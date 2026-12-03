import SwiftUI

/// Golden sand dunes behind every page in the Desert look: a real photo ("Sunset over rolling sand dunes" by Philipp,
/// Unsplash licence, free for apps), darkened so cream text stays readable straight on top of it.
struct DesertBackdrop: View {
    var body: some View {
        Color.black
            .overlay {
                Image("DesertPhoto").resizable().scaledToFill()
            }
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0),
                                       .init(color: .black.opacity(0.18), location: 0.45),
                                       .init(color: .black.opacity(0.4), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// A clear night sky: deep blue fading to the horizon, a soft band of the Milky Way and many stars.
struct NightBackdrop: View {
    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let full = CGRect(origin: .zero, size: size)
            context.fill(Path(full), with: .linearGradient(
                Gradient(stops: [.init(color: Self.rgb(0x03050F), location: 0), .init(color: Self.rgb(0x0A1230), location: 0.55),
                                 .init(color: Self.rgb(0x1B2350), location: 0.85), .init(color: Self.rgb(0x2C2A55), location: 1)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            // Milky Way: a few soft overlapping glows along a diagonal.
            var band = context
            band.addFilter(.blur(radius: min(size.width, size.height) * 0.06))
            for step in 0..<7 {
                let t = CGFloat(step) / 6
                let center = CGPoint(x: size.width * (-0.05 + 1.1 * t), y: size.height * (0.75 - 0.6 * t))
                let r = min(size.width, size.height) * (0.16 + 0.05 * sin(t * 9))
                band.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r * 0.45, width: r * 2, height: r * 0.9)),
                          with: .color(Self.rgb(0x8C8FD0).opacity(0.10)))
            }
            // Stars: placed by a fixed generator so they never jump between launches.
            var generator = StarGenerator(seed: 0x5EED)
            let count = Int(size.width * size.height / 2600)
            for _ in 0..<count {
                let x = generator.next() * size.width, y = generator.next() * size.height * 0.92
                let magnitude = pow(generator.next(), 3)          // most stars faint, a few bright
                let radius = 0.4 + magnitude * 1.5
                let alpha = 0.35 + magnitude * 0.65
                let warm = generator.next() > 0.8
                let color = warm ? Self.rgb(0xFFE3B8) : Self.rgb(0xE6ECFF)
                if magnitude > 0.55 {
                    context.fill(Path(ellipseIn: CGRect(x: x - radius * 4, y: y - radius * 4, width: radius * 8, height: radius * 8)),
                                 with: .radialGradient(Gradient(colors: [color.opacity(0.35), color.opacity(0)]),
                                                       center: CGPoint(x: x, y: y), startRadius: 0, endRadius: radius * 4))
                }
                context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                             with: .color(color.opacity(alpha)))
            }
            // A faint glow at the horizon.
            context.fill(Path(full), with: .linearGradient(
                Gradient(colors: [.clear, Self.rgb(0x4A3F7A).opacity(0.35)]),
                startPoint: CGPoint(x: 0, y: size.height * 0.7), endPoint: CGPoint(x: 0, y: size.height)))
        }
        .background(Self.rgb(0x05081A))
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Deep, quiet midnight: near-black with a faint blue lift at the bottom and a thin crescent moon high on the right.
/// No stars or picture, so it is the calmest and darkest look.
struct MidnightBackdrop: View {
    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let full = CGRect(origin: .zero, size: size)
            context.fill(Path(full), with: .linearGradient(
                Gradient(stops: [.init(color: Self.rgb(0x010103), location: 0), .init(color: Self.rgb(0x03040A), location: 0.6),
                                 .init(color: Self.rgb(0x080B18), location: 1)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            let radius = min(size.width, size.height) * 0.032
            let center = CGPoint(x: size.width * 0.8, y: max(radius * 3, size.height * 0.06))
            // A very soft moonlight haze around the crescent.
            context.fill(Path(full), with: .radialGradient(
                Gradient(colors: [Self.rgb(0x9AA6D6).opacity(0.10), Self.rgb(0x9AA6D6).opacity(0)]),
                center: center, startRadius: radius, endRadius: radius * 9))
            // The crescent: a pale disc with an offset disc cut out of it.
            context.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                           with: .color(Self.rgb(0xF6F2E8)))
                layer.blendMode = .destinationOut
                let shift = CGPoint(x: center.x - radius * 0.34, y: center.y - radius * 0.2)
                layer.fill(Path(ellipseIn: CGRect(x: shift.x - radius * 0.95, y: shift.y - radius * 0.95, width: radius * 1.9, height: radius * 1.9)),
                           with: .color(.black))
            }
        }
        .background(Self.rgb(0x020205))
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// White and calm, with a pale moon high on the right.
struct MoonBackdrop: View {
    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let full = CGRect(origin: .zero, size: size)
            context.fill(Path(full), with: .linearGradient(
                Gradient(colors: [Self.rgb(0xF4F5FA), Self.rgb(0xFFFFFF), Self.rgb(0xFBF8F2)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            let radius = min(size.width, size.height) * 0.105
            let center = CGPoint(x: size.width * 0.84, y: max(radius * 1.25, size.height * 0.1))
            // A faint cool wash of sky around the moon so it reads against the white page.
            context.fill(Path(full), with: .radialGradient(
                Gradient(colors: [Self.rgb(0xE3E8F4).opacity(0.9), Self.rgb(0xEEF1F8).opacity(0.5), Self.rgb(0xFFFFFF).opacity(0)]),
                center: center, startRadius: radius * 0.9, endRadius: radius * 4.5))
            // Soft glow just outside the edge.
            var glow = context
            glow.addFilter(.blur(radius: radius * 0.18))
            glow.fill(Path(ellipseIn: CGRect(x: center.x - radius * 1.06, y: center.y - radius * 1.06, width: radius * 2.12, height: radius * 2.12)),
                      with: .color(Self.rgb(0xF6F8FF)))

            let disc = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            // Pale disc, brightest towards the upper left and slightly darker at the rim (limb darkening).
            context.fill(disc, with: .radialGradient(
                Gradient(stops: [.init(color: Self.rgb(0xFBFAF6), location: 0), .init(color: Self.rgb(0xEDECE6), location: 0.7),
                                 .init(color: Self.rgb(0xD9D8D3), location: 1)]),
                center: CGPoint(x: center.x - radius * 0.25, y: center.y - radius * 0.25), startRadius: 0, endRadius: radius * 1.3))

            // The dark "seas": soft, uneven grey patches, blurred so they look like the real moon.
            var seas = context
            seas.clip(to: disc)
            seas.addFilter(.blur(radius: radius * 0.035))
            let patches: [(CGFloat, CGFloat, CGFloat, CGFloat, Double)] = [   // x, y, width, height, darkness
                (-0.42, -0.28, 0.42, 0.34, 0.55), (-0.18, -0.42, 0.30, 0.22, 0.45),   // Imbrium
                (-0.62, 0.05, 0.36, 0.62, 0.42), (-0.48, 0.32, 0.30, 0.30, 0.35),     // Procellarum
                (0.08, -0.32, 0.24, 0.22, 0.5), (0.30, -0.12, 0.30, 0.26, 0.5),       // Serenitatis, Tranquillitatis
                (0.52, -0.30, 0.16, 0.14, 0.45), (0.40, 0.12, 0.18, 0.16, 0.4),        // Crisium, Fecunditatis
                (-0.12, 0.28, 0.26, 0.20, 0.38), (0.12, 0.08, 0.14, 0.12, 0.3),         // Nubium, Vaporum
            ]
            for (x, y, w, h, darkness) in patches {
                let rect = CGRect(x: center.x + (x - w / 2) * radius, y: center.y + (y - h / 2) * radius, width: w * radius * 2, height: h * radius * 2)
                seas.fill(Path(ellipseIn: rect), with: .color(Self.rgb(0xA4A19A).opacity(darkness * 0.8)))
            }
            // A few small craters: a bright one near the bottom and some faint rings.
            var craters = context
            craters.clip(to: disc)
            for (x, y, r, bright) in [(-0.12, 0.64, 0.05, true), (0.55, 0.35, 0.04, false), (-0.30, 0.55, 0.035, false),
                                      (0.20, 0.55, 0.03, false), (-0.70, -0.45, 0.03, false)] as [(CGFloat, CGFloat, CGFloat, Bool)] {
                let rect = CGRect(x: center.x + (x - r) * radius, y: center.y + (y - r) * radius, width: r * radius * 2, height: r * radius * 2)
                if bright {
                    craters.fill(Path(ellipseIn: rect.insetBy(dx: -r * radius * 1.2, dy: -r * radius * 1.2)),
                                 with: .radialGradient(Gradient(colors: [.white.opacity(0.7), .white.opacity(0)]),
                                                       center: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0, endRadius: r * radius * 2.4))
                    craters.fill(Path(ellipseIn: rect), with: .color(.white))
                } else {
                    craters.stroke(Path(ellipseIn: rect), with: .color(Self.rgb(0xB8B6B0).opacity(0.6)), lineWidth: 0.7)
                }
            }
            // A thin soft rim.
            context.stroke(disc, with: .color(Self.rgb(0xC9CCD8).opacity(0.5)), lineWidth: 0.8)
        }
        .background(Color.white)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// A tiny fixed random sequence (SplitMix64) so the stars sit in the same places every time.
private struct StarGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> CGFloat {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return CGFloat(z >> 11) / CGFloat(1 << 53)
    }
}

/// The chosen look's background: dunes, night sky, midnight or moon.
struct LookBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(AppLook.storageKey) private var look = AppLook.desert
    var body: some View {
        if colorScheme == .light { MoonBackdrop() }
        else if look == .night { NightBackdrop() }
        else if look == .midnight { MidnightBackdrop() }
        else { DesertBackdrop() }
    }
}

/// A page background: the look's scene with the page's own see-through tint on top.
/// Each page draws its own, so pages never show through one another.
private struct HearthCanvasModifier: ViewModifier {
    let tint: Color
    func body(content: Content) -> some View {
        content.background { ZStack { LookBackdrop(); tint }.ignoresSafeArea() }
    }
}

extension View {
    func hearthCanvas(_ tint: Color = AppTheme.canvas) -> some View { modifier(HearthCanvasModifier(tint: tint)) }
}
