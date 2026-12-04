import AnelliCore
import AppKit
import SwiftUI

struct SetupView: View {
    let model: SetupModel
    @Bindable var addAccount: AddAccountFlow
    let finish: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage)
                .resizable()
                .frame(width: 76, height: 76)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text("Welcome to Anelli")
                    .font(.system(size: 17, weight: .semibold))
                Text("Let’s connect your Claude accounts. It takes about a minute, and nothing changes in Claude Code until you switch.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            steps
            HStack {
                Button("Quit") { NSApp.terminate(nil) }
                Spacer()
                Button("Continue", action: finish)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.checklist.canContinue)
            }
        }
        .padding(EdgeInsets(top: 6, leading: 28, bottom: 24, trailing: 28))
        .frame(width: 500)
        .sheet(isPresented: $addAccount.isPresented) {
            AddAccountSheet(flow: addAccount)
        }
    }

    private var steps: some View {
        let list = model.checklist
        return VStack(spacing: 0) {
            SetupStepRow(title: "Claude Code", detail: list.claudeCodeDetail, mark: list.mark(.claudeCode)) {
                if list.claudeCode == .missing {
                    Link("Get Claude Code", destination: Self.claudeCodePage)
                        .font(.callout)
                }
            }
            Divider()
            SetupStepRow(title: "claude-swap", detail: SetupChecklist.cswapDetail, mark: list.mark(.cswap)) {
                CSwapInstallStatus(model: model)
            }
            Divider()
            SetupStepRow(title: "Save your first account", detail: SetupChecklist.accountDetail, mark: list.mark(.account)) {
                if list.mark(.account) == .current {
                    Button("Save Account…") {
                        Task { await model.saveFirstAccount() }
                    }
                    .padding(.top, 4)
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
        }
    }

    private static let claudeCodePage = URL(string: "https://claude.com/claude-code") ?? URL(fileURLWithPath: "/")
}

struct SetupStepRow<Extra: View>: View {
    let title: String
    let detail: String
    let mark: SetupChecklist.Mark
    @ViewBuilder let extra: () -> Extra

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            StepMark(mark: mark)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(mark == .waiting ? .secondary : .primary)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                extra()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Self.spoken(mark))
    }

    static func spoken(_ mark: SetupChecklist.Mark) -> String {
        switch mark {
        case .done: "Done"
        case .current: "Next step"
        case .waiting: "Not yet"
        }
    }
}

struct StepMark: View {
    let mark: SetupChecklist.Mark

    var body: some View {
        switch mark {
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .resizable()
                .foregroundStyle(.white, .green)
                .frame(width: 20, height: 20)
        case .current:
            Circle()
                .strokeBorder(Color.accentColor, lineWidth: 2)
                .overlay { Circle().fill(Color.accentColor).frame(width: 8, height: 8) }
                .frame(width: 20, height: 20)
        case .waiting:
            Circle()
                .strokeBorder(.tertiary, lineWidth: 1.5)
                .frame(width: 20, height: 20)
        }
    }
}

struct CSwapInstallStatus: View {
    let model: SetupModel

    var body: some View {
        switch model.cswap {
        case .checking, .installed:
            EmptyView()
        case let .missing(installer):
            VStack(alignment: .leading, spacing: 4) {
                command(installer?.command ?? Installer.suggestedCommand)
                if installer == nil {
                    Link("Install uv first", destination: Self.uvPage)
                        .font(.callout)
                } else {
                    Button("Install") {
                        Task { await model.install() }
                    }
                }
            }
            .padding(.top, 4)
        case let .installing(installer):
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    ProgressView()
                        .progressViewStyle(.linear)
                    Text("Installing…")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                command(installer.command)
            }
            .padding(.top, 6)
        case let .failed(problem):
            VStack(alignment: .leading, spacing: 4) {
                Text(problem)
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                Button("Try Again") {
                    Task { await model.retry() }
                }
            }
            .padding(.top, 4)
        }
    }

    private func command(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
    }

    private static let uvPage = URL(string: "https://docs.astral.sh/uv/") ?? URL(fileURLWithPath: "/")
}
