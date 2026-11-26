import AppKit
import Testing
import ThermalCore
@testable import ThermalDeck

@MainActor @Test func menuBarGroupsProfilesAndKeepsMaximumAvailableForRestoration() async throws {
    let model = AppModel(source: DemoSource(), workspace: NotificationCenter())
    let deadline = ContinuousClock.now + .seconds(5)
    while model.snapshot.fans.count != 2, .now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(model.snapshot.fans.count == 2)
    let menu = NSMenu()
    func rebuild() { MenuBarStatusController.populate(menu, model: model, target: nil) }
    rebuild()
    #expect(menu.items.filter { !$0.isSeparatorItem }.map(\.title) == ["Show ThermalDeck", "Profiles", "Max Speed", "Quit"])
    let profiles = try #require(menu.item(withTitle: "Profiles")?.submenu)
    #expect(profiles.items.map(\.title) == ["Automatic", "Quiet", "Balanced", "Performance", "Custom"])
    #expect(profiles.item(withTitle: "Automatic")?.state == .on)
    #expect(profiles.item(withTitle: "Custom")?.isEnabled == false)
    #expect(profiles.item(withTitle: "Performance")?.isEnabled == true)

    model.preferences.storedPercentCurve = CoolingPreset.quiet.curve
    model.activateCurve(CoolingPreset.balanced.curve, name: "Balanced")
    rebuild()
    #expect(menu.item(withTitle: "Profiles")?.submenu?.item(withTitle: "Balanced")?.state == .on)
    #expect(menu.item(withTitle: "Profiles")?.submenu?.item(withTitle: "Custom")?.isEnabled == true)

    model.toggleMaximumFans()
    rebuild()
    #expect(menu.item(withTitle: "Max Speed")?.state == .on)
    #expect(menu.item(withTitle: "Max Speed")?.isEnabled == true)
    #expect(menu.item(withTitle: "Max Speed")?.toolTip == "Restore Balanced")
    model.toggleMaximumFans()
    rebuild()
    #expect(menu.item(withTitle: "Max Speed")?.state == .off)
    #expect(menu.item(withTitle: "Profiles")?.submenu?.item(withTitle: "Balanced")?.state == .on)
}
