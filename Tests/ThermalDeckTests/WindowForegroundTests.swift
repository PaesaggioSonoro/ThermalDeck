import Foundation
import Testing
@testable import ThermalDeck

@MainActor @Test func foregroundRequestWaitsForWindowAndActivationThenStops() async throws {
    let request = WindowForegroundRequest()
    let state = ForegroundTestState()
    request.start(interval: .milliseconds(5)) {
        state.calls += 1
        return state.windowReady && state.appActive
    } completion: { state.completions.append($0) }
    #expect(state.calls == 0) // The menu action must return before ordering the window.
    #expect(request.isPending)
    try await waitForForegroundTest { state.calls > 0 }
    state.windowReady = true
    let beforeActivation = state.calls
    try await waitForForegroundTest { state.calls > beforeActivation }
    #expect(state.completions.isEmpty)
    state.appActive = true
    try await waitForForegroundTest { !request.isPending }
    let finishedCalls = state.calls
    try await Task.sleep(for: .milliseconds(20))
    #expect(state.calls == finishedCalls)
    #expect(state.completions == [true])
}

@MainActor private final class ForegroundTestState {
    var windowReady = false
    var appActive = false
    var calls = 0
    var completions: [Bool] = []
}

@MainActor @Test func closingOrReplacingForegroundRequestCancelsOldFocusWork() async throws {
    let request = WindowForegroundRequest()
    var oldCalls = 0
    var oldCompletions = 0
    request.start(interval: .milliseconds(5)) {
        oldCalls += 1
        return false
    } completion: { _ in oldCompletions += 1 }
    try await waitForForegroundTest { oldCalls > 0 }
    request.cancel()
    let cancelledCalls = oldCalls
    try await Task.sleep(for: .milliseconds(20))
    #expect(!request.isPending)
    #expect(oldCalls == cancelledCalls)
    #expect(oldCompletions == 0)

    var replacementFinished = false
    request.start {
        request.start(focus: { true }, completion: { replacementFinished = $0 })
        return true
    } completion: { _ in oldCompletions += 1 }
    try await waitForForegroundTest { replacementFinished }
    #expect(!request.isPending)
    #expect(oldCompletions == 0)
}

@MainActor @Test func foregroundRequestTimesOutInsteadOfRepeatedlyStealingFocus() async throws {
    let request = WindowForegroundRequest()
    var calls = 0
    var result: Bool?
    request.start(attempts: 3, interval: .milliseconds(1)) {
        calls += 1
        return false
    } completion: { result = $0 }
    try await waitForForegroundTest { result != nil }
    #expect(result == false)
    #expect(calls == 3)
    #expect(!request.isPending)
}

@MainActor private func waitForForegroundTest(_ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(2)
    while !condition(), .now < deadline { try await Task.sleep(for: .milliseconds(1)) }
    #expect(condition())
}
