import Foundation

/// A short user-initiated handoff, bounded so it cannot keep reclaiming focus.
@MainActor
final class WindowForegroundRequest {
    private var task: Task<Void, Never>?
    private(set) var isPending = false

    func start(attempts: Int = 20, interval: Duration = .milliseconds(50),
               focus: @escaping @MainActor () -> Bool,
               completion: @escaping @MainActor (Bool) -> Void) {
        cancel()
        isPending = true
        task = Task { @MainActor [weak self] in
            // Leave the status-menu action before changing key-window/activation state.
            await Task.yield()
            for attempt in 0..<attempts {
                guard !Task.isCancelled else { return }
                let focused = focus()
                guard !Task.isCancelled else { return }
                if focused {
                    self?.finish(focused: true, completion: completion)
                    return
                }
                if attempt + 1 < attempts {
                    do { try await Task.sleep(for: interval) }
                    catch { return }
                }
            }
            self?.finish(focused: false, completion: completion)
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        isPending = false
    }

    private func finish(focused: Bool, completion: (Bool) -> Void) {
        task = nil
        isPending = false
        completion(focused)
    }
}
