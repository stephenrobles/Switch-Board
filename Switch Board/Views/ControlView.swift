import SwiftUI

struct ControlView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if model.target == nil || (!model.state.isReady && model.connection != .reconnecting) {
                ConnectView()
            } else {
                SwitcherView()
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .background(Color(white: 0.09))
        .toolbar { toolbar }
        .navigationTitle(model.isReady ? model.state.modelName : "Switch Board")
        .navigationSubtitle(subtitle)
    }

    private var subtitle: String {
        model.connectionNote
            ?? [model.isDemo ? "Simulated" : model.address, VideoStandard.name(model.state.videoMode)].compactMap { $0 }.joined(separator: "  ·  ")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("MultiView", systemImage: "rectangle.split.2x2") { openWindow(id: WindowID.multiview) }
                .help("Open the MultiView window")
            Button("Keyboard Shortcuts", systemImage: "keyboard") { openWindow(id: WindowID.shortcuts) }
                .help("Set keyboard shortcuts")
            if model.target != nil {
                Button("Disconnect", systemImage: "eject") { model.disconnect() }
                    .help("Disconnect and choose another ATEM")
            }
        }
    }
}

struct ConnectView: View {
    @Environment(AppModel.self) private var model
    @State private var typed = ""
    @State private var isInvalid = false

    var body: some View {
        VStack(spacing: 24) {
            if let target = model.target {
                connecting(to: target)
            } else {
                chooser
            }
        }
        .frame(maxWidth: 440)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { typed = model.preferences.typedAddress }
    }

    private func connecting(to target: SwitcherTarget) -> some View {
        VStack(spacing: 14) {
            ProgressView()
            Text("Connecting to \(target.displayName)…").font(.title3)
            Text(model.connection == .refused
                ? "The ATEM has no free connections. Quit another app that controls it, and Switch Board will get in."
                : "Check that it is switched on and on the same network as this Mac.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Cancel") { model.disconnect() }
        }
    }

    @ViewBuilder private var chooser: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ATEMs on Your Network").font(.headline)
            VStack(spacing: 0) {
                if model.discovery.isBlocked {
                    blocked
                } else if model.discovery.switchers.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Looking for ATEMs…").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64)
                } else {
                    ForEach(model.discovery.switchers) { switcher in
                        if switcher.id != model.discovery.switchers.first?.id { Divider() }
                        row(switcher)
                    }
                }
            }
            .background(Color.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        VStack(alignment: .leading, spacing: 8) {
            Text("Connect by IP Address").font(.headline)
            HStack {
                TextField("IP address", text: $typed, prompt: Text("IP address, such as 192.168.1.240"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .onSubmit(connectToTyped)
                    .onChange(of: typed) { isInvalid = false }
                Button("Connect", action: connectToTyped)
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if isInvalid {
                Text("That isn’t an IP address or host name. An address looks like 192.168.1.240.")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("No ATEM Here?").font(.headline)
                Text("Try every button and shortcut on a simulated one.").foregroundStyle(.secondary)
            }
            Spacer()
            Button("Try the Demo") { model.connect(to: .demo) }
        }
    }

    private func row(_ switcher: DiscoveredSwitcher) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(switcher.name).fontWeight(.medium)
                Text([switcher.model == switcher.name ? nil : switcher.model, switcher.address].compactMap { $0 }.joined(separator: "  ·  "))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Connect") { model.connect(to: .discovered(name: switcher.name)) }
                .buttonStyle(.borderedProminent)
        }
        .padding(12)
    }

    private var blocked: some View {
        VStack(spacing: 10) {
            Text("Switch Board can’t look for ATEMs because macOS is blocking its access to your local network.")
                .multilineTextAlignment(.center)
            HStack {
                Link("Open Privacy Settings", destination: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")!)
                Button("Try Again") { model.discovery.restart() }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
    }

    private func connectToTyped() {
        guard let target = SwitcherTarget(typed: typed) else {
            isInvalid = true
            return
        }
        model.preferences.typedAddress = typed
        model.connect(to: target)
    }
}
