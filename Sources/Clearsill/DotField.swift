// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// Showing storage as a grid of cells was inspired by the look of Lunarion31/Sweep
// (https://github.com/Lunarion31/Sweep). The drawing, layout and motion here were
// written for Clearsill and share no code with it.

import SwiftUI

/// One coloured part of a ``DotField``.
struct DotSegment: Equatable, Identifiable {
    let id: String
    let color: Color
    /// Share of the whole field, from 0 to 1.
    let fraction: Double
    var opacity = 1.0
}

/// A chart made of round dots, each standing for an equal share of the whole.
///
/// Dots fill column by column. When the data changes, only the dots that change
/// turn over, in a wave from the leading edge. While `isScanning` is true, a band
/// of light passes across the field. The view redraws only while it is moving.
struct DotField: View {
    let segments: [DotSegment]
    var rows = 9
    /// Distance between the centres of neighbouring dots.
    var pitch: CGFloat = 11
    var isScanning = false
    /// The segment to pick out by dimming the others.
    var highlight: String?

    @State private var previous: [DotSegment] = []
    @State private var changed = Date.distantPast
    @State private var isSettling = false
    @State private var lastHighlight: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How long a change takes to cross the field.
    private static let duration = 1.15

    var body: some View {
        let moves = (isScanning || isSettling) && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 40, paused: !moves)) { timeline in
            DotCanvas(
                segments: segments, previous: previous, rows: rows, pitch: pitch,
                elapsed: isSettling && !reduceMotion ? timeline.date.timeIntervalSince(changed) : .infinity,
                sweep: isScanning && !reduceMotion ? timeline.date.timeIntervalSinceReferenceDate : nil,
                highlight: highlight ?? lastHighlight, dimming: highlight == nil ? 0 : 1)
        }
        .frame(height: CGFloat(rows) * pitch)
        .animation(.smooth(duration: 0.25), value: highlight)
        .onAppear { restart(from: []) }
        .onChange(of: segments) { old, _ in restart(from: old) }
        .onChange(of: highlight) { old, new in lastHighlight = new ?? old }
        .task(id: changed) {
            try? await Task.sleep(for: .seconds(Self.duration))
            if !Task.isCancelled { isSettling = false }
        }
        .accessibilityHidden(true) // The same figures are always given as text nearby.
    }

    private func restart(from old: [DotSegment]) {
        previous = old
        changed = .now
        isSettling = true
    }
}

/// Draws a single frame of a ``DotField``.
private struct DotCanvas: View, Animatable {
    let segments: [DotSegment]
    let previous: [DotSegment]
    let rows: Int
    let pitch: CGFloat
    /// Seconds since the data changed.
    let elapsed: Double
    /// Clock for the band of light, or nil when it is off.
    let sweep: Double?
    let highlight: String?
    var dimming: Double

    // Only the dimming is interpolated by SwiftUI; time drives everything else.
    nonisolated var animatableData: Double {
        get { dimming }
        set { dimming = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let columns = max(1, Int(size.width / pitch))
            let count = columns * rows
            // Spread the remainder so the field reaches both edges.
            let step = size.width / CGFloat(columns)
            let current = Self.assign(segments, count: count)
            // Once a change has finished, the previous data no longer matters.
            let earlier = elapsed.isFinite ? previous : segments
            let old = elapsed.isFinite ? Self.assign(earlier, count: count) : current
            let radius = pitch * 0.36
            // Looking up a colour for the current appearance is slow, so each is
            // resolved once for a frame and not once for every dot.
            let colors = segments.map { context.resolve(.color($0.color)) }
            let earlierColors = elapsed.isFinite ? earlier.map { context.resolve(.color($0.color)) } : colors
            let empty = context.resolve(.color(Theme.emptyDot)), light = context.resolve(.color(.primary))

            for index in 0..<count {
                let column = index / rows, row = index % rows
                let across = Double(column) / Double(columns)
                var scale = 1.0
                var segment = current[index].map { segments[$0] }
                var color = current[index].map { colors[$0] } ?? empty

                let before = old[index].map { earlier[$0] }
                if elapsed.isFinite, before?.id != segment?.id || before?.opacity != segment?.opacity {
                    let delay = across * 0.6 + Self.noise(index) * 0.12
                    let progress = min(1, max(0, (elapsed - delay) / 0.42))
                    // Shrink away the old dot, then let the new one spring in.
                    if progress < 0.35 {
                        segment = before
                        color = old[index].map { earlierColors[$0] } ?? empty
                        scale = 1 - progress / 0.35 * 0.8
                    } else {
                        scale = 0.2 + 0.8 * Self.overshoot((progress - 0.35) / 0.65)
                    }
                }

                var opacity = segment?.opacity ?? 1
                if segment?.id != highlight { opacity *= 1 - 0.78 * dimming }
                if let sweep {
                    // A slanted band, like light through a window.
                    let position = (sweep * 0.55).truncatingRemainder(dividingBy: 1.5) - 0.25
                    let distance = across + Double(row) / Double(rows) * 0.12 - position
                    let glow = exp(-distance * distance / 0.006)
                    scale *= 1 + 0.38 * glow
                    if segment == nil, glow > 0.02 {
                        Self.dot(in: context, column: column, row: row, step: step, pitch: pitch, radius: radius * scale,
                                 color: light, opacity: 0.5 * glow)
                    }
                    opacity = min(1, opacity * (0.75 + 0.5 * glow))
                }
                Self.dot(in: context, column: column, row: row, step: step, pitch: pitch, radius: radius * scale,
                         color: color, opacity: opacity)
            }
        }
    }

    private static func dot(in context: GraphicsContext, column: Int, row: Int, step: CGFloat, pitch: CGFloat,
                            radius: CGFloat, color: GraphicsContext.Shading, opacity: Double) {
        var context = context
        context.opacity = opacity
        let center = CGPoint(x: (CGFloat(column) + 0.5) * step, y: (CGFloat(row) + 0.5) * pitch)
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: color)
    }

    /// The segment each dot belongs to. A segment that is not empty always gets a
    /// dot, however small it is.
    private static func assign(_ segments: [DotSegment], count: Int) -> [Int?] {
        var result = [Int?](repeating: nil, count: count)
        var end = 0, total = 0.0
        for (index, segment) in segments.enumerated() where segment.fraction > 0 {
            total += segment.fraction
            let next = min(count, max(end + 1, Int((total * Double(count)).rounded())))
            for dot in end..<max(end, next) { result[dot] = index }
            end = max(end, next)
        }
        return result
    }

    /// A fixed pseudo-random value from 0 to 1, so the wave has a soft edge.
    private static func noise(_ index: Int) -> Double {
        let value = sin(Double(index) * 12.9898) * 43_758.5453
        return value - value.rounded(.down)
    }

    private static func overshoot(_ progress: Double) -> Double {
        let p = progress - 1
        return 1 + 2.4 * p * p * p + 1.4 * p * p
    }
}

/// A row of dots that compares one value with the largest in its list.
struct DotMeter: View {
    let fraction: Double
    let color: Color
    var count = 10

    var body: some View {
        let filled = max(1, Int((fraction * Double(count)).rounded()))
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { index in
                Circle().fill(index < filled ? color : Theme.emptyDot).frame(width: 5, height: 5)
            }
        }
        .animation(.smooth(duration: 0.4), value: filled)
        .accessibilityHidden(true)
    }
}

/// Shown while waiting: a short strip of dots with light passing over it.
struct DotLoader: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(spacing: 14) {
            DotField(segments: [], rows: 5, pitch: 10, isScanning: true).frame(width: 220)
            Text(title).font(.headline)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 340)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Dots that drop off the screen when something has been cleaned.
struct FallingDots: View {
    let colors: [Color]
    let started: Date
    static let duration = 1.5

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSince(started)
                guard time < Self.duration, !colors.isEmpty else { return }
                for index in 0..<110 {
                    // Each dot gets its own starting place, delay and drift.
                    let a = Self.random(index, 1), b = Self.random(index, 2), c = Self.random(index, 3)
                    let t = time - a * 0.35
                    guard t > 0 else { continue }
                    let x = size.width * (0.04 + 0.92 * b) + (c - 0.5) * 70 * t
                    let y = 90 + 90 * a - 90 * c * t + 1150 * t * t / 2
                    let radius = 3 + 2 * c
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)),
                                 with: .color(colors[index % colors.count].opacity(max(0, 1 - t / 1.1))))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func random(_ index: Int, _ salt: Double) -> Double {
        let value = sin(Double(index) * 78.233 + salt * 37.719) * 43_758.5453
        return value - value.rounded(.down)
    }
}

extension View {
    /// Plays ``FallingDots`` once over the view for each new celebration.
    func celebrates(_ event: (date: Date, slots: [Int])?) -> some View {
        modifier(Celebration(date: event?.date, slots: event?.slots ?? []))
    }
}

private struct Celebration: ViewModifier {
    let date: Date?
    let slots: [Int]
    @State private var playing: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if let playing {
                    FallingDots(colors: slots.isEmpty ? [.primary] : slots.map(Theme.color), started: playing)
                }
            }
            .onChange(of: date) { playing = reduceMotion ? nil : date }
            .task(id: playing) {
                guard playing != nil else { return }
                try? await Task.sleep(for: .seconds(FallingDots.duration))
                if !Task.isCancelled { playing = nil }
            }
    }
}
