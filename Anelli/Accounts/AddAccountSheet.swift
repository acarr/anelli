import AnelliCore
import SwiftUI

struct AddAccountSheet: View {
    @Bindable var flow: AddAccountFlow

    static let help = "To add a different account, click Sign In With Another Account. Claude Code opens in Terminal to sign in, "
        + "then this sheet picks it up. Don’t sign out of Claude Code first, or the account you’re leaving may lose its saved login."

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Account")
                .font(.headline)
            status
                .fixedSize(horizontal: false, vertical: true)
            Form {
                if case let .ready(.unsaved(email, plan)) = flow.step {
                    LabeledContent("Signed in as", value: [email, plan].compactMap(\.self).joined(separator: " · "))
                }
                TextField("Name", text: $flow.name, prompt: Text("Optional"))
                Toggle("Include in auto-switch", isOn: $flow.includeInRotation)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, -20)
            Text(Self.help)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            buttons
        }
        .padding(20)
        .frame(width: 480)
    }

    @ViewBuilder private var status: some View {
        switch flow.step {
        case .checking:
            ProgressView("Checking Claude Code’s login…")
                .controlSize(.small)
        case let .ready(login):
            Text(login.summary)
        case .waitingForSignIn:
            ProgressView("Finish signing in in Terminal. This sheet picks it up when you come back.")
                .controlSize(.small)
        case let .failed(message):
            Text(message)
                .foregroundStyle(.secondary)
        }
    }

    private var buttons: some View {
        HStack {
            Button("Sign In With Another Account…") {
                flow.signInWithAnotherAccount()
            }
            .disabled(flow.isWorking)
            Spacer()
            Button("Cancel", role: .cancel) {
                flow.cancel()
            }
            .keyboardShortcut(.cancelAction)
            if flow.offersAdd {
                Button("Add Account") {
                    Task { await flow.add() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!flow.canAdd)
            }
        }
    }
}
