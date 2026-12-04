import AnelliCore
import SwiftUI

struct AutoSwitchPane: View {
    @Bindable var settings: AppSettings
    let store: AccountStore
    @State private var draftThreshold: Double?

    var body: some View {
        Form {
            onOff
            Group {
                whenToSwitch
                rotation
            }
            .disabled(!settings.autoSwitch)
        }
        .formStyle(.grouped)
        .task { await store.reloadConfig() }
    }

    private var onOff: some View {
        Section {
            Toggle(isOn: $settings.autoSwitch) {
                Text("Switch accounts automatically")
                Text("Moves to another account before the active one runs out")
            }
        }
    }

    private var whenToSwitch: some View {
        Section {
            LabeledContent {
                HStack(spacing: 10) {
                    Slider(value: threshold, in: Self.range) { editing in
                        guard !editing, let draftThreshold else { return }
                        commit(draftThreshold)
                    }
                    .frame(width: 200)
                    .accessibilityValue("\(Int(threshold.wrappedValue)) percent")
                    Text("\(Int(threshold.wrappedValue))%")
                        .monospacedDigit()
                        .foregroundStyle(detailStyle)
                        .frame(width: 36, alignment: .trailing)
                }
            } label: {
                Text("Switch when a limit reaches")
                    .foregroundStyle(labelStyle)
            }
            Picker(selection: Binding(get: { store.target }, set: { target in
                Task { await store.setTarget(target) }
            })) {
                ForEach(SwitchTarget.allCases, id: \.self) { target in
                    Text(target.title).tag(target)
                }
            } label: {
                Text("Switch to")
                    .foregroundStyle(labelStyle)
            }
        } header: {
            Text("When to Switch")
        } footer: {
            Text("“Limit” means the most-used one: usually the 5-hour session on Pro and Max, and the week on Ultra.")
                .foregroundStyle(.secondary)
        }
    }

    private var rotation: some View {
        Section {
            if store.accounts.isEmpty {
                Text("No saved accounts yet")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.accounts) { account in
                Toggle(isOn: Binding(get: { account.inRotation }, set: { included in
                    Task { await store.setRotation(account.number, included: included) }
                })) {
                    Text(account.name) + Text(account.plan.map { " · \($0)" } ?? "").foregroundStyle(detailStyle)
                }
                .toggleStyle(.checkbox)
            }
        } header: {
            Text("Rotation")
        } footer: {
            Text("Claude Code picks up the new account the next time it starts, or within a few minutes.")
                .foregroundStyle(.secondary)
        }
    }

    private var labelStyle: HierarchicalShapeStyle {
        settings.autoSwitch ? .primary : .tertiary
    }

    private var detailStyle: HierarchicalShapeStyle {
        settings.autoSwitch ? .secondary : .tertiary
    }

    private static let range = Double(AutoSwitchThreshold.range.lowerBound) ... Double(AutoSwitchThreshold.range.upperBound)

    private var threshold: Binding<Double> {
        Binding(get: { draftThreshold ?? Double(store.threshold) }, set: { draftThreshold = $0.rounded() })
    }

    private func commit(_ value: Double) {
        let percent = AutoSwitchThreshold.clamped(value)
        Task {
            await store.setThreshold(percent)
            draftThreshold = nil
        }
    }
}
