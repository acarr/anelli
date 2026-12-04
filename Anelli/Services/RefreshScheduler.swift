import AnelliCore
import AppKit

@MainActor
final class RefreshScheduler {
    private var task: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?
    private let action: @MainActor () async -> Void

    init(action: @escaping @MainActor () async -> Void) {
        self.action = action
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.action() }
        }
    }

    func schedule(_ interval: RefreshInterval) {
        task?.cancel()
        guard let seconds = interval.seconds else {
            task = nil
            return
        }
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, let self else { return }
                await action()
            }
        }
    }
}
