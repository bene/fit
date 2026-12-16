//
//  Theme.swift
//  fit
//
//  Chalk & iron: a cool chalk-grey ground, deep steel ink, and the
//  competition bumper-plate colors as the only saturated hues.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Color

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    nonisolated init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
        #elseif canImport(AppKit)
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
        #else
        self.init(hex: light)
        #endif
    }
}

#if canImport(UIKit)
private extension UIColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#elseif canImport(AppKit)
private extension NSColor {
    nonisolated convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#endif

enum Theme {
    /// Chalk-dusted concrete by day, rubber flooring by night.
    static let ground = Color(light: 0xE9ECE8, dark: 0x15171A)
    static let surface = Color(light: 0xFAFBF9, dark: 0x1F2226)
    static let sunken = Color(light: 0xDDE1DC, dark: 0x0F1113)
    static let ink = Color(light: 0x13202D, dark: 0xECEFF1)
    static let inkSoft = Color(light: 0x5A6571, dark: 0x9AA4AE)
    static let inkFaint = Color(light: 0x98A1A9, dark: 0x5D656E)
    static let line = Color(light: 0xD2D7D1, dark: 0x2E3238)

    /// The 15 kg plate. Reserved for the one primary action on a screen.
    static let plateYellow = Color(hex: 0xF4B400)
    static let onYellow = Color(hex: 0x13202D)
    /// Inverted card: ink ground with chalk text.
    static let inkCard = Color(light: 0x13202D, dark: 0x262B31)
    static let onInk = Color(hex: 0xEEF1EE)

    static let tint = Color(light: 0x1F4FBF, dark: 0x7FA2F5)
    static let up = Color(light: 0x1E7F48, dark: 0x4CC27F)
    static let caution = Color(light: 0x9A6400, dark: 0xF4B400)
    static let down = Color(light: 0xBF3A2B, dark: 0xF2675A)
}

extension MuscleGroup {
    var color: Color {
        switch self {
        case .chest: Color(light: 0xD23A2E, dark: 0xF0604F)
        case .back: Color(light: 0x2456C8, dark: 0x6D93F2)
        case .shoulders: Color(light: 0xD99A00, dark: 0xF4B400)
        case .biceps: Color(light: 0x23924F, dark: 0x4CC27F)
        case .triceps: Color(light: 0x0B8E9C, dark: 0x3EC3CF)
        case .forearms: Color(light: 0x8B6A45, dark: 0xC09A6E)
        case .core: Color(light: 0x6E4FE0, dark: 0x9F86F7)
        case .quads: Color(light: 0xE0661A, dark: 0xF58A45)
        case .hamstrings: Color(light: 0xA8326F, dark: 0xD9619E)
        case .glutes: Color(light: 0xD5547C, dark: 0xF184A6)
        case .calves: Color(light: 0x4F6E7D, dark: 0x8AAAB9)
        }
    }
}

/// Competition bumper colors, heaviest first.
enum PlateColor {
    static func color(tier: Int) -> Color {
        switch tier {
        case 0: Color(hex: 0xD23A2E) // 25 red
        case 1: Color(hex: 0x2456C8) // 20 blue
        case 2: Color(hex: 0xF4B400) // 15 yellow
        case 3: Color(hex: 0x23924F) // 10 green
        case 4: Color(hex: 0xF2F2EE) // 5 white
        case 5: Color(hex: 0xD23A2E) // 2.5 red change plate
        default: Color(hex: 0xA9B0B6) // 1.25 chrome
        }
    }

    /// Relative diameter: the big four bumpers share a diameter and differ in thickness.
    static func height(tier: Int) -> CGFloat {
        [1, 1, 1, 1, 0.74, 0.56, 0.46][min(tier, 6)]
    }

    static func thickness(tier: Int) -> CGFloat {
        [15, 13, 11, 9, 8, 6, 5][min(tier, 6)]
    }
}

// MARK: - Type

extension Font {
    /// Expanded, heavy grotesque: the numerals stamped into iron plates.
    static func stamp(_ style: Font.TextStyle, _ weight: Font.Weight = .black) -> Font {
        .system(style, weight: weight).width(.expanded)
    }

    static func stamp(size: CGFloat, _ weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
}

// MARK: - Buttons

struct PlateButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.stamp(.headline, .heavy))
            .foregroundStyle(Theme.onYellow)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Theme.plateYellow, in: .rect(cornerRadius: 18, style: .continuous))
            .overlay(alignment: .bottom) {
                // The rubber edge of a bumper plate.
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.onYellow.opacity(0.12), lineWidth: 1)
            }
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

struct RoundIconButtonStyle: ButtonStyle {
    var size: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.38, weight: .bold))
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .background(Theme.sunken, in: .circle)
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.5), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PlateButtonStyle {
    static var plate: PlateButtonStyle { PlateButtonStyle() }
}

// MARK: - Muscle chips

/// Small, non-interactive tag: colored pip + name.
struct MuscleTag: View {
    let group: MuscleGroup

    var body: some View {
        HStack(spacing: 5) {
            Capsule().fill(group.color).frame(width: 4, height: 10)
            Text(group.name)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.ink.opacity(0.8))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(group.color.opacity(0.13), in: .capsule)
    }
}

/// Selectable chip used for filters and the editor.
struct MuscleChip: View {
    let group: MuscleGroup
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isSelected ? Theme.onInk : group.color)
                    .frame(width: 7, height: 7)
                Text(group.name)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? .white : Theme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isSelected ? group.color : Theme.surface, in: .capsule)
            .overlay(Capsule().strokeBorder(isSelected ? .clear : Theme.line, lineWidth: 1))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct MuscleFilterBar: View {
    @Binding var selection: Set<MuscleGroup>
    var available: [MuscleGroup] = MuscleGroup.allCases

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if !selection.isEmpty {
                    Button {
                        withAnimation(.snappy) { selection.removeAll() }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 36, height: 36)
                            .background(Theme.sunken, in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear filter")
                    .transition(.scale.combined(with: .opacity))
                }
                ForEach(available) { group in
                    MuscleChip(group: group, isSelected: selection.contains(group)) {
                        withAnimation(.snappy) {
                            if selection.contains(group) { selection.remove(group) } else { selection.insert(group) }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }
}

/// A short stack of plates, one per muscle group: the visual signature for a workout.
struct PlateStripe: View {
    let groups: [MuscleGroup]
    var height: CGFloat = 6

    var body: some View {
        HStack(spacing: 2) {
            ForEach(groups) { group in
                RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                    .fill(group.color)
                    .frame(height: height)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(groups.map(\.name).formatted(.list(type: .and)))
    }
}

// MARK: - Pill picker

/// Segmented control in the app's own style: an ink pill slides to the selection.
struct PillPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Theme.ground : Theme.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Theme.ink)
                                    .matchedGeometryEffect(id: "pill", in: namespace)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.sunken, in: .capsule)
        // Only the pill animates. What the picker controls decides for itself, so a screen
        // full of changing numbers doesn't cross-fade every one of them.
        .animation(.snappy(duration: 0.25), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > bounds.width {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

// MARK: - Section header

struct SectionTitle: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.stamp(.title3, .heavy))
                .foregroundStyle(Theme.ink)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }
}

// MARK: - Platform helpers

extension View {
    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    func screenBackground() -> some View {
        background(Theme.ground.ignoresSafeArea())
    }
}
