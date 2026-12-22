// SPDX-License-Identifier: BSD-3-Clause AND GPL-3.0-only
// Part of Clearsill.
//
// Derived from SquarifiedTreemap.swift in Mac Sai
// (https://github.com/iliyami/MacSai), Copyright (c) 2026, Mac Sai Contributors,
// BSD 3-Clause License. See LICENSES/BSD-3-Clause-MacSai.txt.
// Modified for Clearsill in December 2026: made generic, and rewritten to extend a
// row in place instead of copying it.
//
// The algorithm is from Bruls, Huizing and van Wijk, "Squarified Treemaps" (2000).

import CoreGraphics

/// Lays out weights as rectangles whose areas are in proportion, keeping each
/// rectangle as close to a square as possible.
public enum Treemap {
    /// Returns one rectangle per weight, in the same order.
    ///
    /// - Parameter weights: Positive values, largest first.
    public static func layout(_ weights: [Double], in bounds: CGRect) -> [CGRect] {
        let total = weights.reduce(0, +)
        guard total > 0, bounds.width > 0, bounds.height > 0 else { return weights.map { _ in .zero } }
        let scale = Double(bounds.width * bounds.height) / total
        let areas = weights.map { $0 * scale }

        var rectangles: [CGRect] = []
        var free = bounds
        var start = 0
        while start < areas.count {
            let side = Double(min(free.width, free.height))
            var end = start + 1
            var sum = areas[start]
            var worst = worstRatio(largest: areas[start], smallest: areas[start], sum: sum, side: side)
            // Extend the row for as long as that does not make its shapes longer.
            while end < areas.count {
                let next = worstRatio(largest: areas[start], smallest: areas[end], sum: sum + areas[end], side: side)
                guard next <= worst else { break }
                sum += areas[end]
                worst = next
                end += 1
            }
            place(areas[start..<end], sum: sum, in: &free, into: &rectangles)
            start = end
        }
        return rectangles
    }

    private static func worstRatio(largest: Double, smallest: Double, sum: Double, side: Double) -> Double {
        guard smallest > 0, side > 0 else { return .infinity }
        let square = side * side
        return max(square * largest / (sum * sum), sum * sum / (square * smallest))
    }

    /// Fills a strip along the shorter side of the free space, then removes it.
    private static func place(_ row: ArraySlice<Double>, sum: Double, in free: inout CGRect,
                              into rectangles: inout [CGRect]) {
        let isWide = free.width >= free.height
        let side = isWide ? free.height : free.width
        guard side > 0, sum > 0 else {
            rectangles += row.map { _ in .zero }
            return
        }
        let thickness = CGFloat(sum) / side
        var offset: CGFloat = 0
        for area in row {
            let length = CGFloat(area) / thickness
            rectangles.append(isWide
                ? CGRect(x: free.minX, y: free.minY + offset, width: thickness, height: length)
                : CGRect(x: free.minX + offset, y: free.minY, width: length, height: thickness))
            offset += length
        }
        if isWide {
            free.origin.x += thickness
            free.size.width = max(0, free.width - thickness)
        } else {
            free.origin.y += thickness
            free.size.height = max(0, free.height - thickness)
        }
    }
}
