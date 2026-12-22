// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import SwiftUI

// Liquid Glass is available from macOS 26. These helpers use the system's own
// effect there, and standard materials on macOS 14 and 15. Following Apple's
// guidance, glass is kept for controls that float above content, and is not
// applied to the lists themselves.

extension View {
    /// Places the view on a floating glass panel.
    @ViewBuilder
    func glassPanel(cornerRadius: CGFloat = 22, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            glassEffect(.regular.tint(tint), in: shape)
        } else {
            background(tint.map { AnyShapeStyle($0.opacity(0.18)) } ?? AnyShapeStyle(.clear), in: shape)
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.separator))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        }
    }

    /// The main action of a screen.
    @ViewBuilder
    func prominentGlassButton() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glassProminent).controlSize(.large)
        } else {
            buttonStyle(.borderedProminent).controlSize(.large)
        }
    }

    /// A secondary action.
    @ViewBuilder
    func glassButton() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}

/// Lets neighbouring glass shapes blend into each other where that is supported.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 16
    @ViewBuilder let content: Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

/// The soft wash of colour behind the Overview, which gives the glass something
/// to bend.
struct SkyBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let strength = colorScheme == .dark ? 0.35 : 0.5
        LinearGradient(colors: [.cyan.opacity(strength), .blue.opacity(strength * 0.55), .orange.opacity(strength * 0.4)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .background(.background)
            .ignoresSafeArea()
    }
}
