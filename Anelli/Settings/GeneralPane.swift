import AnelliCore
import KeyboardShortcuts
import SwiftUI

struct GeneralPane: View {
    @Bindable var settings: AppSettings
    let store: AccountStore
    let loginItem: LoginItem
    @Bindable var updater: Updater
    let chooseCSwap: () -> Void

    var body: some View {
        Form {
            startup
            notifications
            shortcuts
            cswap
            updates
        }
        .formStyle(.grouped)
    }

    private var startup: some View {
        Section("Startup") {
            Toggle("Launch at login", isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.set(enabled: $0) }))
            Picker("Refresh usage", selection: $settings.refreshInterval) {
                ForEach(RefreshInterval.allCases, id: \.self) { interval in
                    Text(interval.title).tag(interval)
                }
            }
        }
    }

    private var notifications: some View {
        Section("Notifications") {
            Toggle(isOn: $settings.notifyNearLimit) {
                Text("When an account is near its limit")
                Text("Uses “Near the limit means” from Menu Bar settings")
            }
            Toggle("When auto-switch changes accounts", isOn: $settings.notifySwitch)
            Toggle("When a limit resets", isOn: $settings.notifyReset)
        }
    }

    private var shortcuts: some View {
        Section("Keyboard Shortcuts") {
            KeyboardShortcuts.Recorder("Open menu", name: .openMenu)
            KeyboardShortcuts.Recorder("Switch to best account", name: .switchToBest)
        }
    }

    private var cswap: some View {
        Section {
            LabeledContent {
                Button("Choose…", action: chooseCSwap)
            } label: {
                Text(cswapPath)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                ConnectionStatus(store: store)
            }
        } header: {
            Text("claude-swap")
        } footer: {
            Text("Accounts, logins and switching are handled by claude-swap. Anelli reads from it and tells it what to do.")
                .foregroundStyle(.secondary)
        }
    }

    private var updates: some View {
        Section("Updates") {
            Toggle("Check for updates automatically", isOn: $updater.checksAutomatically)
                .disabled(!updater.isAvailable)
            LabeledContent("Anelli \(Self.version)") {
                Button("Check Now", action: updater.checkNow)
                    .disabled(!updater.isAvailable)
            }
        }
    }

    private var cswapPath: String {
        let custom = (settings.cswapPath as NSString).abbreviatingWithTildeInPath
        if !settings.cswapPath.isEmpty {
            return custom
        }
        return store.source.path.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "Not found"
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}

struct ConnectionStatus: View {
    let store: AccountStore

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isConnected ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(text)
        }
    }

    private var isConnected: Bool {
        store.phase == .ready && !store.failed
    }

    private var text: String {
        if isConnected {
            let count = store.accounts.count
            return "Connected · \(count) \(count == 1 ? "account" : "accounts")"
        }
        if store.phase == .starting, !store.failed {
            return "Connecting…"
        }
        return store.problem ?? InfoLine.unreachable
    }
}
