// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import AppKit
import ClearsillCore
import SwiftUI

// The interface is black and white. Colour is kept for data, so that when
// something is coloured it always means something.

enum Theme {
    /// The window: white, or black.
    static let page = Color(light: 0xFFFFFF, dark: 0x000000)
    /// Panels on the page.
    static let card = Color(light: 0xF5F5F5, dark: 0x121212)
    /// Solid black, or near white. Unlike `.primary`, it is not made translucent
    /// when it is drawn on glass.
    static let ink = Color(light: 0x111111, dark: 0xF4F4F4)
    static let line = Color(light: 0xE4E4E4, dark: 0x262626)
    /// A dot that stands for nothing, such as free space.
    static let emptyDot = Color.primary.opacity(0.12)
    /// A dot for space that is used but not broken down.
    static let neutralDot = Color(light: 0x8E8E8E, dark: 0x7C7C7C)
    static let radius: CGFloat = 20

    /// Chart colours, in a fixed order chosen so that neighbours stay distinct
    /// with the common kinds of colour blindness, in both appearances.
    private static let series: [(color: Color, whiteTextInLight: Bool)] = [
        (Color(light: 0x257DE0, dark: 0x338CED), true),
        (Color(light: 0xF47230, dark: 0xE76624), false),
        (Color(light: 0x00B894, dark: 0x00A888), false),
        (Color(light: 0xF2A600, dark: 0xD28E05), false),
        (Color(light: 0xEE7FAC, dark: 0xE24D8B), false),
        (Color(light: 0x008A17, dark: 0x0AAC23), true),
        (Color(light: 0x6A4CE2, dark: 0x9887EF), true),
        (Color(light: 0xEC4647, dark: 0xEB6263), false),
    ]

    static let seriesCount = series.count

    /// The colour of a series. Anything past the last one is grey: repeating a
    /// colour would suggest that two things are related.
    static func color(_ slot: Int?) -> Color {
        guard let slot, series.indices.contains(slot) else { return neutralDot }
        return series[slot].color
    }

    /// Text that is legible on a filled area of the series colour. The dark
    /// appearance uses lighter steps, on which black always has more contrast.
    static func text(on slot: Int?) -> Color {
        guard let slot, series.indices.contains(slot) else { return .primary }
        return series[slot].whiteTextInLight ? Color(light: 0xFFFFFF, dark: 0x000000) : .black
    }
}

extension Color {
    /// A colour with separate values for the light and dark appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

/// The app's appearance setting.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

// MARK: - Surfaces

extension View {
    /// A flat panel for content.
    func card(padding: CGFloat = 18) -> some View {
        self.padding(padding)
            .background(Theme.card, in: .rect(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.line))
    }

    /// A faint wash behind a row under the pointer.
    func hoverHighlight() -> some View { modifier(HoverHighlight()) }

    /// Fades and lifts the view into place, later for a higher index.
    func entrance(_ index: Int = 0) -> some View { modifier(Entrance(index: index)) }
}

private struct HoverHighlight: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.primary.opacity(isHovered ? 0.05 : 0)).padding(.horizontal, -8))
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .animation(.smooth(duration: 0.15), value: isHovered)
    }
}

private struct Entrance: ViewModifier {
    let index: Int
    @State private var isVisible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible || reduceMotion ? 0 : 14)
            .onAppear {
                // Rows far down a list should not keep the reader waiting.
                let delay = reduceMotion ? 0 : Double(min(index, 10)) * 0.045
                withAnimation(.smooth(duration: 0.45).delay(delay)) { isVisible = true }
            }
    }
}

// MARK: - Controls

/// The main action: a solid capsule, black on white or white on black.
struct InkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.page)
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(Theme.ink.opacity(isHovered ? 0.82 : 1), in: .capsule)
            .opacity(isEnabled ? 1 : 0.28)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: configuration.isPressed)
            .animation(.smooth(duration: 0.2), value: isHovered)
            .onHover { isHovered = $0 && isEnabled }
            .contentShape(.capsule)
    }
}

/// A secondary action inside a panel: an outlined capsule that fills on hover.
struct OutlineButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .foregroundStyle(isHovered ? Theme.page : .primary)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(.primary.opacity(isHovered ? 1 : 0), in: .capsule)
            .overlay(Capsule().strokeBorder(.primary.opacity(0.28)))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .animation(.smooth(duration: 0.18), value: isHovered)
            .onHover { isHovered = $0 && isEnabled }
            .contentShape(.capsule)
    }
}

/// A round checkbox that fills with ink and draws its tick.
struct InkCheckboxStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            ZStack {
                Circle().strokeBorder(.primary.opacity(0.35), lineWidth: 1.5)
                Circle().fill(.primary).scaleEffect(configuration.isOn ? 1 : 0.01)
                Tick().trim(from: 0, to: configuration.isOn ? 1 : 0)
                    .stroke(Theme.page, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .padding(5)
            }
            .frame(width: 19, height: 19)
            .padding(4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.3)
        .animation(.spring(duration: 0.28, bounce: 0.3), value: configuration.isOn)
        // Keep the role, name and value of an ordinary checkbox for VoiceOver.
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.checkbox)
        }
    }

    private struct Tick: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY * 0.88))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.18))
            }
        }
    }
}

// MARK: - Numbers

/// A file size set large, whose digits roll when it changes.
struct SizeText: View {
    let bytes: Int64
    var size: CGFloat = 44
    @State private var shown: Int64 = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let parts = shown.byteText.split(whereSeparator: \.isWhitespace)
        HStack(alignment: .firstTextBaseline, spacing: size * 0.14) {
            Text(parts.first.map(String.init) ?? "0")
                .font(.system(size: size, weight: .semibold)).fontWidth(.expanded).monospacedDigit()
                .contentTransition(reduceMotion ? .identity : .numericText(value: Double(shown)))
            Text(parts.dropFirst().joined(separator: " "))
                .font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize()
        .onAppear { withAnimation(.smooth(duration: 0.8)) { shown = bytes } }
        .onChange(of: bytes) { withAnimation(.smooth(duration: 0.5)) { shown = bytes } }
        .accessibilityElement()
        .accessibilityLabel(bytes.byteText)
    }
}
