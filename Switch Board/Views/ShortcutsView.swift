import SwiftUI
import UniformTypeIdentifiers

/// Every action of the ATEM, with its key.
struct ShortcutsView: View {
    private enum Filter: Hashable {
        case all, assigned, category(ActionCategory)
    }

    @Environment(AppModel.self) private var model
    @State private var filter: Filter? = .all
    @State private var search = ""
    @State private var isRestoring = false
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var importError: String?

    var body: some View {
        NavigationSplitView {
            List(selection: $filter) {
                Section {
                    Label("All Actions", systemImage: "square.grid.2x2").tag(Filter.all)
                    Label("With a Shortcut", systemImage: "keyboard").tag(Filter.assigned)
                }
                Section("Actions") {
                    ForEach(categories) { Label($0.title, systemImage: $0.symbol).tag(Filter.category($0)) }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
        } detail: {
            list
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Search Actions")
        .toolbar {
            Menu("More", systemImage: "ellipsis.circle") {
                Button("Import Shortcuts…") { isImporting = true }
                Button("Export Shortcuts…") { isExporting = true }
                Divider()
                Button("Restore Default Shortcuts…") { isRestoring = true }
            }
        }
        .frame(minWidth: 680, minHeight: 420)
        .confirmationDialog("Restore the default shortcuts?", isPresented: $isRestoring) {
            Button("Restore Defaults", role: .destructive) { model.shortcuts.restoreDefaults() }
        } message: {
            Text("Every shortcut you have set is replaced: number keys for Preview, Shift and a number for Program, Space for Cut and Return for Auto.")
        }
        .fileExporter(isPresented: $isExporting, document: ShortcutsFile(shortcuts: model.shortcuts.store.shortcuts), contentType: .json, defaultFilename: "Switch Board Shortcuts") { _ in }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json], onCompletion: importShortcuts)
        .alert("Those shortcuts couldn’t be imported", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
        } message: {
            Text(importError ?? "")
        }
    }

    private var categories: [ActionCategory] {
        let present = Set(model.catalog.items.map(\.category))
        return ActionCategory.allCases.filter(present.contains)
    }

    private var groups: [ActionCatalog.Group] {
        switch filter {
        case .category(let category):
            return model.catalog.groups(in: category, matching: search)
        case .assigned:
            let shortcuts = model.shortcuts.store.shortcuts
            return model.catalog.groups(in: nil, matching: search).compactMap { group in
                let items = group.items.filter { shortcuts[$0.id] != nil }
                return items.isEmpty ? nil : .init(title: group.title, items: items)
            }
        case .all, nil:
            return model.catalog.groups(in: nil, matching: search)
        }
    }

    private var list: some View {
        let groups = groups
        return List {
            ForEach(groups) { group in
                Section(group.title) {
                    ForEach(group.items) { item in
                        HStack(spacing: 16) {
                            Text(item.title)
                            Spacer()
                            WorksEverywhereToggle(actionID: item.id)
                                .font(.callout)
                                .opacity(model.shortcuts.store.shortcuts[item.id] == nil ? 0 : 1)
                            ShortcutRecorder(actionID: item.id)
                        }
                        .padding(.vertical, 1)
                        .contentShape(.rect)
                        .contextMenu { CopyScriptButtons(actionID: item.id) }
                    }
                }
            }
        }
        .overlay {
            if groups.isEmpty {
                if search.isEmpty {
                    ContentUnavailableView("No Shortcuts", systemImage: "keyboard", description: Text("Choose an action and press Add Key."))
                } else {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .navigationTitle("Keyboard Shortcuts")
    }

    private func importShortcuts(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            model.shortcuts.replaceAll(with: try JSONDecoder().decode([String: Shortcut].self, from: Data(contentsOf: url)))
        } catch is DecodingError {
            importError = "The file isn’t a list of shortcuts exported from Switch Board."
        } catch {
            importError = error.localizedDescription
        }
    }
}

nonisolated struct ShortcutsFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    var shortcuts: [String: Shortcut]

    init(shortcuts: [String: Shortcut]) { self.shortcuts = shortcuts }

    init(configuration: ReadConfiguration) throws {
        shortcuts = try JSONDecoder().decode([String: Shortcut].self, from: configuration.file.regularFileContents ?? Data())
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try encoder.encode(shortcuts))
    }
}
