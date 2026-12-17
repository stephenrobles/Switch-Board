import SwiftUI

extension Color {
    static let program = Color(red: 0.93, green: 0.16, blue: 0.14)
    static let preview = Color(red: 0.13, green: 0.72, blue: 0.30)
    static let armed = Color(red: 0.96, green: 0.74, blue: 0.18)
    static let panel = Color(white: 0.13)
    static let keycap = Color(white: 0.24)
}

/// A switcher key: dark when idle, lit in its colour when active, with its shortcut in the corner.
struct PanelButtonStyle: ButtonStyle {
    var isLit = false
    var tint = Color.armed
    var shortcut: String?
    var height: CGFloat = 34

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        configuration.label
            .font(.system(size: height > 44 ? 13 : 12, weight: .semibold))
            .lineLimit(2)
            .minimumScaleFactor(0.75)
            .multilineTextAlignment(.center)
            .foregroundStyle(isLit ? (tint == .armed ? Color.black : .white) : Color(white: 0.9))
            .padding(.horizontal, 5)
            .padding(.bottom, shortcut != nil && height > 44 ? 12 : 0)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(isLit ? tint : .keycap, in: shape)
            .overlay(alignment: .bottom) {
                if let shortcut, height > 44 {
                    Text(shortcut)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isLit ? (tint == .armed ? Color.black.opacity(0.7) : .white.opacity(0.85)) : Color(white: 0.65))
                        .lineLimit(1)
                        .padding(.bottom, 5)
                }
            }
            .overlay { shape.strokeBorder(.white.opacity(isLit ? 0.35 : 0.08)) }
            .brightness(configuration.isPressed ? 0.12 : 0)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(shape)
    }
}

/// A button for one action. Right-click it to give the action a keyboard shortcut.
struct ActionButton: View {
    let action: ActionKind
    let label: String
    var symbol: String?
    var isLit = false
    var tint = Color.armed
    var height: CGFloat = 34

    @Environment(AppModel.self) private var model
    @State private var isEditingShortcut = false

    init(_ label: String, _ action: ActionKind, symbol: String? = nil, isLit: Bool = false, tint: Color = .armed, height: CGFloat = 34) {
        self.action = action
        self.label = label
        self.symbol = symbol
        self.isLit = isLit
        self.tint = tint
        self.height = height
    }

    var body: some View {
        let shortcut = model.shortcuts.store[action]?.combo.display
        let title = model.catalog[action.id]?.title ?? label
        Button { model.perform(action) } label: {
            if let symbol {
                Image(systemName: symbol).accessibilityLabel(label)
            } else {
                Text(label)
            }
        }
        .buttonStyle(PanelButtonStyle(isLit: isLit, tint: tint, shortcut: shortcut, height: height))
        .help(shortcut.map { "\(title)  (\($0))" } ?? title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isLit ? .isSelected : [])
        .contextMenu {
            Button(shortcut == nil ? "Set Keyboard Shortcut…" : "Change Keyboard Shortcut (\(shortcut!))…") { isEditingShortcut = true }
            if shortcut != nil {
                Button("Remove Keyboard Shortcut") { model.shortcuts.clear(action.id) }
            }
            Divider()
            CopyScriptButtons(actionID: action.id)
        }
        .popover(isPresented: $isEditingShortcut, arrowEdge: .bottom) {
            ShortcutPopover(title: title, actionID: action.id)
        }
    }
}

/// A titled block of controls.
struct Panel<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// A pop-up menu of sources that runs an action when one is chosen.
struct SourcePicker: View {
    let title: String
    let sources: [SourceInfo]
    let selected: Int
    let action: (Int) -> ActionKind

    @Environment(AppModel.self) private var model

    var body: some View {
        Picker(title, selection: Binding(get: { selected }, set: { model.perform(action($0)) })) {
            ForEach(sources) { Text($0.name).tag($0.id) }
            if !sources.contains(where: { $0.id == selected }) {
                Text(model.state.source(selected).name).tag(selected)
            }
        }
    }
}
