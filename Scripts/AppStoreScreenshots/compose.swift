//
//  compose.swift
//
//  Composes App Store screenshots (6.9", 1320 × 2868) from raw simulator
//  captures. Rendered with SwiftUI so the headlines use the app's own
//  "stamp" type: SF Pro, expanded width, black weight.
//
//  Usage: Scripts/AppStoreScreenshots/make.sh  (captures, then runs this)
//         compose <raw-dir> <icon.png> <out-dir>
//

import AppKit
import SwiftUI

// MARK: - Palette (mirrors Theme.swift)

extension Color {
    init(_ hex: UInt32, _ opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

enum P {
    static let chalk = Color(0xE9ECE8)
    static let chalkHi = Color(0xF4F6F2)
    static let ink = Color(0x13202D)
    static let inkTop = Color(0x1C2D3E)
    static let inkBottom = Color(0x0B141D)
    static let inkSoft = Color(0x5A6571)
    static let onInk = Color(0xEEF1EE)
    static let onInkSoft = Color(0x9AA8B6)
    static let red = Color(0xD23A2E)
    static let blue = Color(0x2456C8)
    static let yellow = Color(0xF4B400)
    static let green = Color(0x23924F)
}

extension Font {
    static func stamp(_ size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
}

// MARK: - Content

let W: CGFloat = 1320
let H: CGFloat = 2868

struct Callout {
    /// Region of the raw capture, in pixels.
    var crop: CGRect
    /// How much larger than in the phone: the card lifts out of the screen right over its source.
    var zoom: CGFloat = 1.25
    /// Nudge from the source position.
    var offset: CGSize = .zero
    var cornerRadius: CGFloat = 60
    /// Content without its own card gets one.
    var padded = false
    var rotation: Double = 0
}

struct Slide {
    var screen: String
    var dark: Bool
    var eyebrow: String
    var accent: Color
    var headline: String
    var sub: String
    var callout: Callout?
    var showIcon = false
    var phoneTilt: Double = 0
    var chips = false
}

let slides: [Slide] = [
    Slide(screen: "log", dark: true, eyebrow: "SET BY SET", accent: P.yellow,
          headline: "Beat last\ntime.",
          sub: "Every set lined up against your last session, with the plates to load.",
          callout: Callout(crop: CGRect(x: 60, y: 1090, width: 1200, height: 295), zoom: 1.38,
                           offset: CGSize(width: 0, height: 65)),
          showIcon: true),
    Slide(screen: "progress", dark: false, eyebrow: "PROGRESS", accent: P.green,
          headline: "Know what's\nworking.",
          sub: "Records, streaks and stalled lifts, compared with the weeks before.",
          callout: Callout(crop: CGRect(x: 60, y: 704, width: 1200, height: 758), rotation: 1.5)),
    Slide(screen: "detail", dark: true, eyebrow: "EVERY LIFT", accent: P.blue,
          headline: "Watch your\nstrength climb.",
          sub: "Estimated max, monthly gains and records for every exercise.",
          callout: Callout(crop: CGRect(x: 60, y: 842, width: 1200, height: 681), rotation: -1.5)),
    Slide(screen: "today", dark: false, eyebrow: "TODAY", accent: P.red,
          headline: "Your session,\nlive.",
          sub: "Sets, volume and rest timer at a glance, and what to lift next.",
          callout: Callout(crop: CGRect(x: 60, y: 652, width: 1200, height: 1082), zoom: 1.2, rotation: 1.5)),
    Slide(screen: "history", dark: true, eyebrow: "HISTORY", accent: P.yellow,
          headline: "Every week,\naccounted for.",
          sub: "Workouts, tonnage and muscle groups, week by week.",
          callout: Callout(crop: CGRect(x: 40, y: 1160, width: 1240, height: 875), padded: true, rotation: -1.5)),
    Slide(screen: "workout", dark: false, eyebrow: "WORKOUTS", accent: P.blue,
          headline: "Named for\nwhat you hit.",
          sub: "Every workout gets a title and a muscle breakdown, automatically.",
          callout: Callout(crop: CGRect(x: 30, y: 440, width: 1260, height: 520), padded: true, rotation: 1.5)),
    Slide(screen: "library", dark: true, eyebrow: "EXERCISES", accent: P.red,
          headline: "Your lifts.\nYour variants.",
          sub: "Barbell, dumbbell or cable: each variant keeps its own history.",
          chips: true),
]

// MARK: - Images

func loadCG(_ path: String) -> CGImage {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("Cannot read \(path)") }
    return img
}

func save(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    // App Store Connect rejects screenshots with an alpha channel: flatten to RGB.
    let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let flat = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, flat, nil)
    CGImageDestinationFinalize(dest)
}

// MARK: - Device

struct Phone: View {
    static let screenWidth: CGFloat = 1000
    static let bezel: CGFloat = 20
    /// Top of the device frame on the slide.
    static let top: CGFloat = 930
    static var screenOrigin: CGPoint { CGPoint(x: (W - screenWidth) / 2, y: top + bezel) }

    let screen: CGImage
    var screenWidth: CGFloat { Self.screenWidth }

    var body: some View {
        let s = screenWidth / CGFloat(screen.width)
        let screenH = CGFloat(screen.height) * s
        let bezel = Self.bezel
        let rIn: CGFloat = 186 * s
        let rOut = rIn + bezel

        ZStack {
            // Titanium band.
            RoundedRectangle(cornerRadius: rOut, style: .continuous)
                .fill(LinearGradient(colors: [Color(0x4A4F56), Color(0x1D2024), Color(0x2C3035), Color(0x50555C)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: rOut, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05), .white.opacity(0.25)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
            // Black glass border.
            RoundedRectangle(cornerRadius: rOut - 6, style: .continuous)
                .fill(Color.black)
                .padding(6)
            Image(decorative: screen, scale: 1)
                .resizable()
                .frame(width: screenWidth, height: screenH)
                .clipShape(RoundedRectangle(cornerRadius: rIn, style: .continuous))
                .overlay(alignment: .top) {
                    Capsule().fill(Color.black)
                        .frame(width: 375 * s, height: 111 * s)
                        .padding(.top, 33 * s)
                }
        }
        .frame(width: screenWidth + bezel * 2, height: screenH + bezel * 2)
        .background(alignment: .topLeading) {
            // Side buttons, peeking out of the band.
            let button = Color(0x2E3237)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4).fill(button).frame(width: 8, height: 90).offset(x: -5, y: 330)
                RoundedRectangle(cornerRadius: 4).fill(button).frame(width: 8, height: 150).offset(x: -5, y: 470)
                RoundedRectangle(cornerRadius: 4).fill(button).frame(width: 8, height: 150).offset(x: -5, y: 650)
                RoundedRectangle(cornerRadius: 4).fill(button).frame(width: 8, height: 230)
                    .offset(x: screenWidth + bezel * 2 - 3, y: 540)
            }
        }
    }
}

// MARK: - Decoration

/// A bumper plate seen side-on, like the app icon: a tall rounded slab, shaded as a cylinder.
struct PlateSlab: View {
    let color: Color
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: width * 0.32, style: .continuous)
            .fill(color)
            .overlay(
                LinearGradient(stops: [.init(color: .white.opacity(0.18), location: 0),
                                       .init(color: .clear, location: 0.45),
                                       .init(color: .black.opacity(0.28), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: width * 0.32, style: .continuous))
            )
            .overlay(
                LinearGradient(stops: [.init(color: .white.opacity(0.22), location: 0),
                                       .init(color: .clear, location: 0.25),
                                       .init(color: .clear, location: 0.75),
                                       .init(color: .black.opacity(0.25), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .clipShape(RoundedRectangle(cornerRadius: width * 0.32, style: .continuous))
            )
            .frame(width: width, height: height)
    }
}

/// A loaded barbell sleeve: shaft, collar and four competition bumpers.
struct Sleeve: View {
    var scale: CGFloat = 1
    var flipped = false

    var body: some View {
        let plates: [(Color, CGFloat)] = [(P.red, 104), (P.blue, 92), (P.yellow, 80), (P.green, 68)]
        let plateH = 820 * scale
        HStack(spacing: 10 * scale) {
            ForEach(Array(plates.enumerated()), id: \.offset) { _, plate in
                PlateSlab(color: plate.0, width: plate.1 * scale, height: plateH)
            }
            // Collar.
            RoundedRectangle(cornerRadius: 10 * scale)
                .fill(LinearGradient(colors: [Color(0xC9CED3), Color(0x7D858D)], startPoint: .top, endPoint: .bottom))
                .frame(width: 40 * scale, height: 150 * scale)
        }
        .background(
            // Shaft, running through.
            RoundedRectangle(cornerRadius: 30 * scale)
                .fill(LinearGradient(colors: [Color(0xD8DCE0), Color(0x9AA2AA), Color(0x6D757D)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 70 * scale)
                .padding(.horizontal, -400 * scale)
        )
        .scaleEffect(x: flipped ? -1 : 1, y: 1)
    }
}

/// The app's muscle filter chips (MuscleChip in Theme.swift), scattered around the device.
struct ChipCloud: View {
    struct Chip { let name: String; let color: UInt32; let selected: Bool; let at: CGPoint; let tilt: Double }

    let chips: [Chip] = [
        Chip(name: "Chest", color: 0xD23A2E, selected: true, at: CGPoint(x: 230, y: 1800), tilt: -5),
        Chip(name: "Back", color: 0x2456C8, selected: false, at: CGPoint(x: 1120, y: 1620), tilt: 4),
        Chip(name: "Shoulders", color: 0xD99A00, selected: true, at: CGPoint(x: 1040, y: 2000), tilt: -3),
        Chip(name: "Quads", color: 0xE0661A, selected: true, at: CGPoint(x: 1110, y: 2260), tilt: 5),
        Chip(name: "Hamstrings", color: 0xA8326F, selected: false, at: CGPoint(x: 290, y: 2440), tilt: -3),
        Chip(name: "Core", color: 0x6E4FE0, selected: true, at: CGPoint(x: 1060, y: 2700), tilt: -4),
    ]

    var body: some View {
        ZStack {
            ForEach(chips, id: \.name) { chip in
                HStack(spacing: 20) {
                    Circle().fill(chip.selected ? P.onInk : Color(chip.color)).frame(width: 24, height: 24)
                    Text(chip.name)
                }
                .font(.system(size: 52, weight: .semibold))
                .foregroundStyle(chip.selected ? .white : P.ink)
                .padding(.horizontal, 42)
                .padding(.vertical, 28)
                .background(chip.selected ? Color(chip.color) : Color(0xFAFBF9), in: .capsule)
                .overlay(Capsule().strokeBorder(chip.selected ? .white.opacity(0.25) : Color(0xD2D7D1), lineWidth: 2))
                .shadow(color: .black.opacity(0.22), radius: 40, y: 24)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                .rotationEffect(.degrees(chip.tilt))
                .position(chip.at)
            }
        }
        .frame(width: W, height: H)
    }
}

// MARK: - Slide

struct SlideView: View {
    let slide: Slide
    let screen: CGImage
    let icon: CGImage

    var fg: Color { slide.dark ? P.onInk : P.ink }
    var fgSoft: Color { slide.dark ? P.onInkSoft : P.inkSoft }

    var body: some View {
        ZStack(alignment: .top) {
            background

            // Copy.
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 22) {
                    if slide.showIcon {
                        Image(decorative: icon, scale: 1)
                            .resizable()
                            .frame(width: 96, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                    } else {
                        Capsule().fill(slide.accent).frame(width: 14, height: 46)
                    }
                    Text(slide.eyebrow)
                        .font(.stamp(38, .heavy))
                        .tracking(6)
                        .foregroundStyle(slide.dark ? slide.accent : P.ink.opacity(0.62))
                }
                .padding(.bottom, 40)

                Text(slide.headline)
                    .font(.stamp(124))
                    .lineSpacing(-6)
                    .foregroundStyle(fg)
                    .fixedSize(horizontal: false, vertical: true)
                    .minimumScaleFactor(0.6)
                    .lineLimit(2)
                    .padding(.bottom, 34)

                Text(slide.sub)
                    .font(.system(size: 50, weight: .medium))
                    .lineSpacing(8)
                    .foregroundStyle(fgSoft)
                    .frame(maxWidth: 1080, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 110)
            .padding(.top, 200)

            // Device, bleeding off the bottom edge.
            Phone(screen: screen)
                .shadow(color: .black.opacity(slide.dark ? 0.55 : 0.22), radius: 60, y: 40)
                .shadow(color: .black.opacity(slide.dark ? 0.35 : 0.12), radius: 12, y: 6)
                .rotationEffect(.degrees(slide.phoneTilt))
                .position(x: W / 2, y: Phone.top + (CGFloat(screen.height) * Phone.screenWidth / CGFloat(screen.width) + Phone.bezel * 2) / 2)

            if let c = slide.callout {
                callout(c)
            }
            if slide.chips {
                ChipCloud()
            }
        }
        .frame(width: W, height: H)
        .clipped()
    }

    @ViewBuilder
    var background: some View {
        if slide.dark {
            ZStack {
                LinearGradient(colors: [P.inkTop, P.inkBottom], startPoint: .top, endPoint: .bottom)
                // Gym-light glow behind the device.
                RadialGradient(colors: [slide.accent.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 0.62),
                               startRadius: 0, endRadius: 900)
                RadialGradient(colors: [Color(0x2456C8, 0.18), .clear], center: UnitPoint(x: 0.05, y: 0.02),
                               startRadius: 0, endRadius: 900)
            }
        } else {
            ZStack {
                LinearGradient(colors: [P.chalkHi, P.chalk, Color(0xDCE0DB)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [slide.accent.opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: 0.62),
                               startRadius: 0, endRadius: 900)
            }
        }
    }

    func callout(_ c: Callout) -> some View {
        let cropped = screen.cropping(to: c.crop)!
        let s = Phone.screenWidth / CGFloat(screen.width)
        let width = c.crop.width * s * c.zoom + (c.padded ? 80 : 0)
        let center = CGPoint(x: Phone.screenOrigin.x + c.crop.midX * s + c.offset.width,
                             y: Phone.screenOrigin.y + c.crop.midY * s + c.offset.height)
        let innerW = c.padded ? width - 80 : width
        let innerH = innerW * c.crop.height / c.crop.width
        let card = Image(decorative: cropped, scale: 1)
            .resizable()
            .frame(width: innerW, height: innerH)
            .padding(c.padded ? 40 : 0)
            .background(c.padded ? Color(0xE9ECE8) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: c.cornerRadius * innerW / c.crop.width, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: c.cornerRadius * innerW / c.crop.width, style: .continuous)
                    .strokeBorder(.white.opacity(0.6), lineWidth: 2)
            )
        return card
            .shadow(color: .black.opacity(0.32), radius: 70, y: 46)
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            .rotationEffect(.degrees(c.rotation))
            .position(center)
    }
}

// MARK: - Main

@main
struct Compose {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        guard args.count == 4 else {
            print("usage: compose <raw-dir> <icon.png> <out-dir>")
            exit(2)
        }
        let raw = args[1], icon = loadCG(args[2]), out = args[3]
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

        for (index, slide) in slides.enumerated() {
            let screen = loadCG("\(raw)/\(slide.screen).png")
            let renderer = ImageRenderer(content: SlideView(slide: slide, screen: screen, icon: icon))
            renderer.scale = 1
            renderer.proposedSize = ProposedViewSize(width: W, height: H)
            guard let image = renderer.cgImage else { fatalError("render failed: \(slide.screen)") }
            let path = String(format: "%@/%02d-%@.png", out, index + 1, slide.screen)
            save(image, to: path)
            print("wrote \(path) \(image.width)×\(image.height)")
        }
    }
}
