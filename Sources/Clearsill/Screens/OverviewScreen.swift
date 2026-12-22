// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

/// Free space at a glance, and one button that runs the main scans.
struct OverviewScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                if let space = model.space { SpaceRing(space: space) }
                ScanAllButton()
                GlassGroup {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 16)], spacing: 16) {
                        SummaryCard(tool: .junk, review: model.junk, detail: "Caches, logs and old installers")
                        SummaryCard(tool: .projects, review: model.projects, detail: "Build folders of idle projects")
                        SummaryCard(tool: .leftovers, review: model.leftovers, detail: "Files of apps that are gone")
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .background { SkyBackground() }
        .onAppear { model.refreshSpace() }
    }
}

/// A ring that shows how much of the disk is in use.
struct SpaceRing: View {
    let space: VolumeSpace

    var body: some View {
        let fraction = space.total > 0 ? Double(space.used) / Double(space.total) : 0
        ZStack {
            Circle().stroke(.primary.opacity(0.1), lineWidth: 16)
            Circle().trim(from: 0, to: fraction)
                .stroke(fraction > 0.9 ? AnyShapeStyle(.orange) : AnyShapeStyle(.tint),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(space.available.byteText).font(.system(size: 32, weight: .semibold, design: .rounded))
                Text("available of \(space.total.byteText)").font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(width: 210, height: 210)
        .padding(22)
        .glassPanel(cornerRadius: 130)
        .accessibilityElement(children: .combine)
    }
}

struct ScanAllButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let reviews = [model.junk, model.projects, model.leftovers]
        let isBusy = reviews.contains(where: \.isBusy)
        Button {
            Task { await scan(reviews) }
        } label: {
            Label(isBusy ? "Scanning…" : "Scan This Mac", systemImage: "sparkle.magnifyingglass").padding(.horizontal, 10)
        }
        .prominentGlassButton()
        .disabled(isBusy)
        .keyboardShortcut("r")
        .task {
            // `-scan YES` on the command line scans at launch, for screenshots.
            if UserDefaults.standard.bool(forKey: "scan"), model.junk.phase == .idle { await scan(reviews) }
        }
    }

    private func scan(_ reviews: [ReviewModel]) async {
        await withTaskGroup(of: Void.self) { group in
            for review in reviews { group.addTask { await review.scan() } }
        }
        model.refreshSpace()
    }
}

/// The result of one scan. Clicking it opens the tool to review the findings.
struct SummaryCard: View {
    @Environment(AppModel.self) private var model
    let tool: Tool
    let review: ReviewModel
    let detail: String

    var body: some View {
        Button { model.tool = tool } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(tool.title, systemImage: tool.symbol).font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                switch review.phase {
                case .idle: Text("Not scanned").font(.title2.weight(.semibold)).foregroundStyle(.secondary)
                case .scanning: ProgressView().controlSize(.small).frame(height: 28)
                case .ready, .removing: Text(review.size.byteText).font(.title2.weight(.semibold)).monospacedDigit()
                }
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassPanel()
    }
}
