// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

/// The main window: a sidebar of tools and the chosen tool beside it.
struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
        } detail: {
            ZStack {
                Theme.page.ignoresSafeArea()
                ToolView(tool: model.tool)
                    .id(model.tool)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
            }
            .animation(.smooth(duration: 0.28), value: model.tool)
            .navigationTitle(model.tool.title)
        }
        .toggleStyle(InkCheckboxStyle())
    }
}

/// The list of tools, with the state of the disk below it.
struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                row(.overview)
                ForEach(Tool.sections, id: \.title) { section in
                    Text(section.title)
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.leading, 12).padding(.top, 14).padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(section.tools) { row($0) }
                }
                row(.history).padding(.top, 14)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .focusable()
        .focusEffectDisabled()
        .onMoveCommand(perform: move)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let space = model.space { DiskCard(space: space).padding(10) }
        }
    }

    private func row(_ tool: Tool) -> some View {
        SidebarRow(tool: tool, isSelected: model.tool == tool, namespace: selection) { select(tool) }
    }

    private func select(_ tool: Tool) {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.18)) { model.tool = tool }
    }

    /// The arrow keys step through the tools, as they would in a list.
    private func move(_ direction: MoveCommandDirection) {
        let order = [.overview] + Tool.sections.flatMap(\.tools) + [.history]
        guard let index = order.firstIndex(of: model.tool) else { return }
        switch direction {
        case .up where index > 0: select(order[index - 1])
        case .down where index < order.count - 1: select(order[index + 1])
        default: break
        }
    }
}

struct SidebarRow: View {
    let tool: Tool
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: tool.symbol).frame(width: 20)
                Text(tool.title)
                Spacer(minLength: 0)
            }
            .fontWeight(isSelected ? .semibold : .regular)
            .foregroundStyle(isSelected ? AnyShapeStyle(Theme.page) : AnyShapeStyle(.primary))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background {
                // One shape is shared by all rows, so it slides to the new choice.
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.primary)
                        .matchedGeometryEffect(id: "selection", in: namespace)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.primary.opacity(0.07))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Free space, always in view.
struct DiskCard: View {
    let space: VolumeSpace

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(space.available.byteText) free").font(.callout.weight(.semibold)).monospacedDigit()
            DotField(segments: [DotSegment(id: "used", color: .primary, fraction: space.fraction)], rows: 3, pitch: 8)
            Text("of \(space.total.byteText)").font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.06), in: .rect(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

extension VolumeSpace {
    /// The share of the disk in use, from 0 to 1.
    var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

/// Chooses the screen for a tool.
struct ToolView: View {
    @Environment(AppModel.self) private var model
    let tool: Tool

    var body: some View {
        switch tool {
        case .overview: OverviewScreen()
        case .junk:
            ReviewScreen(model: model.junk, emptyTitle: "No Junk Found",
                         emptyDetail: "There is nothing here that can safely be recreated.")
        case .projects:
            ReviewScreen(model: model.projects, emptyTitle: "No Old Builds Found",
                         emptyDetail: "Projects changed recently are not listed. You can change the age in Settings.")
        case .leftovers:
            ReviewScreen(model: model.leftovers, emptyTitle: "No Leftovers Found",
                         emptyDetail: "Every file with an app’s identifier belongs to an app on this Mac.")
        case .largeFiles:
            ReviewScreen(model: model.largeFiles, emptyTitle: "No Large Files Found",
                         emptyDetail: "You can change the minimum size in Settings.")
        case .uninstaller: UninstallerScreen()
        case .duplicates: DuplicatesScreen()
        case .storageMap: StorageMapScreen()
        case .startup: StartupScreen()
        case .memory: MemoryScreen()
        case .maintenance: MaintenanceScreen()
        case .history: HistoryScreen()
        }
    }
}
