// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import ClearsillCore
import SwiftUI

/// Finds identical files in a folder the user chooses.
struct DuplicatesScreen: View {
    @State private var folder = Locations.current.home.appending(path: "Downloads")
    @State private var groups: [DuplicateGroup]?
    @State private var selection: Set<String> = []
    @State private var report: RemovalReport?
    @State private var isBusy = false
    @State private var isChoosing = false

    var body: some View {
        Group {
            if isBusy, groups == nil {
                ProgressView("Comparing files…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let groups, !groups.isEmpty {
                DuplicateList(groups: groups, selection: $selection)
            } else {
                ContentUnavailableView {
                    Label(groups == nil ? "Find Duplicates" : "No Duplicates Found", systemImage: "square.on.square")
                } description: {
                    Text("Files of 1 MB or more in “\(folder.lastPathComponent)” are compared by content. One copy is always kept.")
                } actions: {
                    Button("Search “\(folder.lastPathComponent)”") { Task { await search() } }.prominentGlassButton()
                    Button("Choose Another Folder…") { isChoosing = true }.glassButton()
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if let report {
                    ReportBanner(report: report, undo: { Task { await undo() } }, dismiss: { self.report = nil })
                }
                if let groups, !groups.isEmpty {
                    RemovalBar(count: selection.count, size: selectedSize(in: groups), isBusy: isBusy) {
                        Task { await remove() }
                    }
                }
            }
            .padding(report == nil && groups?.isEmpty != false ? 0 : 16)
        }
        .toolbar {
            Button("Choose Folder", systemImage: "folder") { isChoosing = true }.disabled(isBusy)
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            folder = url
            Task { await search() }
        }
    }

    private func selectedSize(in groups: [DuplicateGroup]) -> Int64 {
        groups.flatMap(\.files).reduce(0) { selection.contains($1.path) ? $0 + $1.size : $0 }
    }

    private func search() async {
        isBusy = true
        groups = nil
        report = nil
        let folder = folder
        let found = await Task.detached {
            await FileFinder(exclusions: Preference.exclusions).duplicates(in: folder)
        }.value
        groups = found
        // Suggest keeping the oldest copy, which is most often the original.
        selection = Set(found.flatMap { $0.files.dropFirst().map(\.path) })
        isBusy = false
    }

    private func remove() async {
        guard let current = groups else { return }
        isBusy = true
        let result = await Cleaner(exclusions: Preference.exclusions).removeDuplicates(selection, from: current)
        await search()
        report = result
    }

    private func undo() async {
        if let id = report?.recordID { _ = try? await History().restore(id) }
        await search()
    }
}

struct DuplicateList: View {
    let groups: [DuplicateGroup]
    @Binding var selection: Set<String>

    var body: some View {
        List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.files) { file in
                        DuplicateRow(file: file, isSelected: Binding {
                            selection.contains(file.path)
                        } set: { isOn in
                            if isOn { selection.insert(file.path) } else { selection.remove(file.path) }
                        }, isLastCopy: !selection.contains(file.path)
                            && group.files.filter { !selection.contains($0.path) }.count == 1)
                    }
                } header: {
                    HStack {
                        Text("\(counted(group.files.count, "copy")) of \(group.files[0].name)")
                        Spacer()
                        Text("Frees \(group.reclaimable.byteText)").monospacedDigit()
                    }
                }
            }
        }
        .listStyle(.inset)
    }
}

struct DuplicateRow: View {
    let file: ScanItem
    @Binding var isSelected: Bool
    /// The remaining copy of a group cannot be selected.
    let isLastCopy: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Select \(file.name)", isOn: $isSelected).labelsHidden().disabled(isLastCopy)
            VStack(alignment: .leading, spacing: 1) {
                Text(file.name).lineLimit(1)
                Text(Locations.current.abbreviate((file.path as NSString).deletingLastPathComponent))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if isLastCopy { Text("Kept").font(.caption).foregroundStyle(.secondary) }
            Text(file.size.byteText).monospacedDigit().foregroundStyle(.secondary)
        }
        .contextMenu { Button("Show in Finder") { reveal(file.path) } }
    }
}
