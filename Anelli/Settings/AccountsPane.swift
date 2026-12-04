import AnelliCore
import SwiftUI

struct AccountsPane: View {
    let store: AccountStore
    @Bindable var addAccount: AddAccountFlow
    let refreshLogin: (Int) -> Void
    @State private var selection: Account.ID?
    @State private var pendingRemoval: Account?
    @State private var names: [Int: String] = [:]

    var body: some View {
        Form {
            accountList
            logins
        }
        .formStyle(.grouped)
        .alert(removalTitle, isPresented: isConfirmingRemoval, presenting: pendingRemoval) { account in
            Button("Remove", role: .destructive) {
                Task { await store.remove(account.number) }
            }
            Button("Cancel", role: .cancel) {
                pendingRemoval = nil
            }
        } message: { _ in
            Text("claude-swap forgets this account’s saved login. Claude Code itself isn’t changed.")
        }
        .sheet(isPresented: $addAccount.isPresented) {
            AddAccountSheet(flow: addAccount)
        }
    }

    private var accountList: some View {
        Section {
            table
            HStack(spacing: 0) {
                Button {
                    Task { await addAccount.begin() }
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 22, height: 18)
                }
                .accessibilityLabel("Add Account")
                Divider()
                    .frame(height: 14)
                Button {
                    pendingRemoval = selectedAccount
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 22, height: 18)
                }
                .disabled(selectedAccount == nil)
                .accessibilityLabel("Remove Account")
                Spacer()
                Text("Double-click a name to rename it")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
        } footer: {
            Text("Unchecked accounts stay saved but auto-switch skips them.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var logins: some View {
        if !loginNotices.isEmpty {
            Section {
                ForEach(loginNotices, id: \.account.id) { notice in
                    LabeledContent {
                        Button("Refresh Login…") { refreshLogin(notice.account.number) }
                    } label: {
                        Text(notice.account.name)
                        Text(notice.text)
                    }
                }
            } header: {
                Text("Logins")
            } footer: {
                Text("Refresh Login opens Terminal so you can sign in to that account again. Your saved settings stay.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var table: some View {
        Table(store.accounts, selection: $selection) {
            TableColumn("") { account in
                Image(systemName: "checkmark")
                    .opacity(account.isActive ? 1 : 0)
                    .accessibilityLabel(account.isActive ? "In use" : "")
            }
            .width(16)
            TableColumn("Name") { account in
                TextField("Name", text: nameBinding(for: account))
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .onSubmit { rename(account) }
            }
            TableColumn("Signed in as") { account in
                Text(account.email)
                    .foregroundStyle(.secondary)
            }
            TableColumn("Plan") { account in
                Text(account.plan ?? "")
            }
            .width(64)
            TableColumn("Rotation") { account in
                Toggle("Include \(account.name) in auto-switch", isOn: rotationBinding(for: account))
                    .labelsHidden()
                    .toggleStyle(.checkbox)
            }
            .width(64)
        }
        .frame(height: 150)
    }

    private var selectedAccount: Account? {
        store.accounts.first { $0.id == selection }
    }

    private var loginNotices: [(account: Account, text: String)] {
        store.accounts.compactMap { account in
            LoginNotice.text(for: account, now: Date()).map { (account, $0) }
        }
    }

    private var removalTitle: String {
        "Remove \(pendingRemoval?.name ?? "this account")?"
    }

    private var isConfirmingRemoval: Binding<Bool> {
        Binding(get: { pendingRemoval != nil }, set: { shown in
            if !shown {
                pendingRemoval = nil
            }
        })
    }

    private func nameBinding(for account: Account) -> Binding<String> {
        Binding(get: { names[account.number] ?? account.name }, set: { names[account.number] = $0 })
    }

    private func rotationBinding(for account: Account) -> Binding<Bool> {
        Binding(get: { account.inRotation }, set: { included in
            Task { await store.setRotation(account.number, included: included) }
        })
    }

    private func rename(_ account: Account) {
        guard let name = names[account.number] else { return }
        Task {
            await store.rename(account.number, to: name)
            names[account.number] = nil
        }
    }
}
