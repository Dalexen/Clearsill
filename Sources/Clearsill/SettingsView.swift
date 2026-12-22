// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.

import AppKit
import ClearsillCore
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            ExclusionSettings().tabItem { Label("Exclusions", systemImage: "hand.raised") }
            CreditsView().tabItem { Label("Credits", systemImage: "heart") }
        }
        .frame(width: 540, height: 440)
    }
}

struct GeneralSettings: View {
    @AppStorage(Preference.showsMenuBarItem) private var showsMenuBarItem = true
    @AppStorage(Preference.appearance) private var appearance = Appearance.system
    @AppStorage(Preference.projectAgeInDays) private var projectAge = 30
    @AppStorage(Preference.largeFileMegabytes) private var largeFileSize = 100

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                ForEach(Appearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Toggle("Show Clearsill in the menu bar", isOn: $showsMenuBarItem)
            Picker("List project builds untouched for", selection: $projectAge) {
                ForEach([14, 30, 90, 180], id: \.self) { Text("\($0) days").tag($0) }
            }
            Picker("List files larger than", selection: $largeFileSize) {
                ForEach([50, 100, 500, 1000], id: \.self) { Text((Int64($0) * 1_000_000).byteText).tag($0) }
            }
            Section {
                Button("Open Full Disk Access Settings…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                        NSWorkspace.shared.open(url)
                    }
                }
            } footer: {
                Text("Optional. macOS hides some folders, such as Safari’s cache, from apps without this access.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct ExclusionSettings: View {
    @State private var folders = Preference.exclusions
    @State private var isChoosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Clearsill never lists or removes anything in these places.").foregroundStyle(.secondary)
            List {
                ForEach(folders, id: \.self) { folder in
                    HStack {
                        Text(Locations.current.abbreviate(folder)).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Remove", systemImage: "minus.circle") { folders.removeAll { $0 == folder } }
                            .labelStyle(.iconOnly).buttonStyle(.plain)
                    }
                }
            }
            Button("Add Folder…") { isChoosing = true }
        }
        .padding(20)
        .onChange(of: folders) { Preference.exclusions = folders }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            folders += urls.map { $0.resolvingSymlinksInPath().path }.filter { !folders.contains($0) }
        }
    }
}

/// The licence and the projects Clearsill builds on. The full notices are in the
/// app bundle, as the licences require for copies in binary form.
struct CreditsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Clearsill \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")").font(.title2.bold())
                Text("""
                    Free software under the GNU General Public License, version 3. You may share and change it under the \
                    terms of that licence. It comes with no warranty, to the extent the law permits.
                    """)
                Text("Builds on the work of").font(.headline)
                ForEach(Credit.all) { credit in
                    VStack(alignment: .leading, spacing: 1) {
                        Link(credit.name, destination: credit.url).font(.callout.weight(.medium))
                        Text("\(credit.licence). \(credit.use)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Button("Licence") { open("LICENSE") }
                    Button("Third-Party Notices") { open("THIRD_PARTY_NOTICES.md") }
                    Link("Source Code", destination: URL(string: "https://github.com/Dalexen/Clearsill")!)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }

    private func open(_ name: String) {
        guard let url = Bundle.main.resourceURL?.appending(path: name) else { return }
        NSWorkspace.shared.open([url], withApplicationAt: URL(filePath: "/System/Applications/TextEdit.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }
}

struct Credit: Identifiable {
    let name: String
    let licence: String
    let use: String
    var id: String { name }
    var url: URL { URL(string: "https://github.com/" + name)! }

    static let all = [
        Credit(name: "Lunarion31/Sweep", licence: "GPL-3.0", use: "Project build folder rules, inspiration for the dot charts"),
        Credit(name: "tw93/Mole", licence: "GPL-3.0", use: "Protected security app identifiers"),
        Credit(name: "iliyami/MacSai", licence: "BSD 3-Clause", use: "Treemap layout, safety approach"),
        Credit(name: "yagcioglutoprak/dusty", licence: "MIT", use: "Cleanup locations, safety approach, memory by app"),
        Credit(name: "Alyetama/Sweep", licence: "MIT", use: "App discovery and leftover matching"),
        Credit(name: "momenbasel/PureMac", licence: "MIT", use: "Duplicate handling rules"),
        Credit(name: "yellowstudio-labs/mintify-app", licence: "MIT", use: "Memory statistics"),
        Credit(name: "HeminWon/CleanMyMac", licence: "MIT", use: "Simulator and CocoaPods tasks"),
        Credit(name: "mythkiven/MacBroom", licence: "Ideas only, no code", use: "Risk grades, staged duplicate search"),
    ]
}

/// The panel behind the menu bar icon.
struct MenuBarView: View {
    @Environment(\.openWindow) private var openWindow
    @State private var space: VolumeSpace?
    @State private var memory: MemoryUsage?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let space {
                VStack(alignment: .leading, spacing: 8) {
                    SizeText(bytes: space.available, size: 30)
                    Text("free of \(space.total.byteText)").font(.callout).foregroundStyle(.secondary)
                    DotField(segments: [DotSegment(id: "used", color: .primary, fraction: space.fraction)], rows: 5, pitch: 9)
                }
            }
            if let memory {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(memory.used.formatted(.byteCount(style: .memory))) of memory in use").font(.callout).monospacedDigit()
                    DotField(segments: [DotSegment(id: "used", color: Theme.color(0), fraction: memory.fraction)], rows: 2, pitch: 9)
                }
            }
            HStack {
                Button("Open Clearsill") {
                    openWindow(id: "main")
                    NSApp.activate()
                }.buttonStyle(InkButtonStyle())
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.glassButton()
            }
        }
        .padding(16)
        .frame(width: 300)
        .onAppear {
            space = .current()
            memory = .current()
        }
    }
}
