import AppKit
import Observation
import ThermalCore

@MainActor
final class MenuBarStatusController: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let item: NSStatusItem
    private let showDashboard: () -> Void
    private let bringOpenWindowForward: () -> Void
    private var displayedValues: [String]?

    init(model: AppModel, showDashboard: @escaping () -> Void, bringOpenWindowForward: @escaping () -> Void) {
        self.model = model
        self.showDashboard = showDashboard
        self.bringOpenWindowForward = bringOpenWindowForward
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        item.button?.imagePosition = .imageOnly
        refresh()
    }

    private func refresh() {
        let values = withObservationTracking {
            model.menuBarValues
        } onChange: { [weak self] in
            Task { @MainActor in self?.refresh() }
        }
        guard displayedValues != values else { return }
        displayedValues = values
        item.button?.image = MenuBarArtwork.image(values: values)
        item.button?.setAccessibilityLabel(([ThermalDeckApp.displayName] + values).joined(separator: ", "))
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        Self.populate(menu, model: model, target: self)
    }

    func menuWillOpen(_ menu: NSMenu) {
        bringOpenWindowForward()
    }

    static func populate(_ menu: NSMenu, model: AppModel, target: AnyObject?) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        addCommand("Show ThermalDeck", action: #selector(openDashboard), target: target, to: menu)
        menu.addItem(.separator())

        let profiles = NSMenu(title: "Profiles")
        profiles.autoenablesItems = false
        for name in ["Automatic"] + CoolingPreset.allCases.map(\.rawValue) + ["Custom"] {
            let enabled = name == "Automatic" ? (model.canUseAutomaticCooling || model.coolingLabel == "Automatic") :
                (model.canSelectCurve && (name != "Custom" || model.preferences.storedPercentCurve != nil))
            let row = addCommand(name, action: #selector(selectProfile(_:)), enabled: enabled, target: target, to: profiles)
            row.representedObject = name
            row.state = model.coolingLabel == name ? .on : .off
        }
        let profileRow = NSMenuItem(title: "Profiles", action: nil, keyEquivalent: "")
        profileRow.submenu = profiles
        menu.addItem(profileRow)

        let maximumActive = model.demoCooling?.previousMode != nil || model.liveCooling?.state == .maximum
        let canToggleMaximum = maximumActive ? (model.demoCooling != nil || model.liveCooling?.canToggle == true) : model.canStartMaximumFans
        let maximum = addCommand("Max Speed", action: #selector(maxFans), enabled: canToggleMaximum, target: target, to: menu)
        maximum.state = maximumActive ? .on : .off
        maximum.toolTip = model.maximumRestoreTitle
        menu.addItem(.separator())
        addCommand("Quit", action: #selector(quit), target: target, to: menu)
    }

    @discardableResult
    private static func addCommand(_ title: String, action: Selector, enabled: Bool = true,
                                   target: AnyObject?, to menu: NSMenu) -> NSMenuItem {
        let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
        row.target = target
        row.isEnabled = enabled
        menu.addItem(row)
        return row
    }

    @objc private func openDashboard() { showDashboard() }
    @objc private func selectProfile(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        if name == "Automatic" { model.useAutomaticCooling() }
        else if name == "Custom" {
            guard model.canSelectCurve else { return }
            model.activateDemoCurve()
        } else if let preset = CoolingPreset(rawValue: name), model.canSelectCurve {
            model.activateCurve(preset.curve, name: preset.rawValue)
        }
    }
    @objc private func maxFans() {
        if model.canStartMaximumFans || model.maximumRestoreTitle != nil { model.toggleMaximumFans() }
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
