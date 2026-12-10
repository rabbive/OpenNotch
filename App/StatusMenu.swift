import AppKit
import OpenNotchCore
import OpenNotchSystem

/// The menu bar icon and its menu, built from the model each time it opens. AppKit rather than SwiftUI,
/// which costs about 4 MB more in an app that stays running.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var isOpen = false
    private static let statusTag = 1

    init(model: AppModel) {
        self.model = model
        super.init()
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "OpenNotch")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        showIcon()
    }

    /// NSStatusItem saves its visibility, so every launch shows it again and the user can't lock themselves out.
    func showIcon() {
        item.isVisible = true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(ActionItem("Black Menu Bar", checked: model.isEnabled) { [model] in model.setEnabled(!model.isEnabled) })
        statusItems().forEach(menu.addItem)
        menu.addItem(.separator())
        menu.addItem(ActionItem("MacBook Screen Only", checked: model.builtinOnly) { [model] in model.setBuiltinOnly(!model.builtinOnly) })
        menu.addItem(picker("Rounded Corners", CornerStyle.allCases, selected: model.corners, title: \.title) { [model] in model.setCorners($0) })
        menu.addItem(picker("Bar Color in Light Mode", BandColor.allCases, selected: model.lightBand, title: \.title) { [model] in model.setBand($0, for: .light) })
        menu.addItem(picker("Bar Color in Dark Mode", BandColor.allCases, selected: model.darkBand, title: \.title) { [model] in model.setBand($0, for: .dark) })
        menu.addItem(ActionItem("Launch at Login", checked: model.launchAtLogin) { [model] in model.setLaunchAtLogin(!model.launchAtLogin) })
        menu.addItem(ActionItem("Hide Menu Bar Icon") { [item] in item.isVisible = false })
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit OpenNotch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    func menuWillOpen(_ menu: NSMenu) {
        isOpen = true
        followStatus()
    }

    func menuDidClose(_ menu: NSMenu) {
        isOpen = false
    }

    /// A paint's progress changes while the menu is open. Only the status lines are replaced, so an open submenu stays open.
    private func followStatus() {
        withObservationTracking { _ = model.statusLines } onChange: { [weak self] in
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated {
                    guard let self, self.isOpen, let menu = self.item.menu else { return }
                    let old = menu.items.filter { $0.tag == Self.statusTag }
                    let index = old.first.map(menu.index(of:)) ?? 1
                    old.forEach(menu.removeItem)
                    for (offset, line) in self.statusItems().enumerated() { menu.insertItem(line, at: index + offset) }
                    self.followStatus()
                }
            }
        }
    }

    /// A status's detail sits in a submenu, so however long it is, the menu keeps its width.
    private func statusItems() -> [NSMenuItem] {
        model.statusLines.map { line in
            let item = NSMenuItem(title: line.title, action: nil, keyEquivalent: "")
            item.tag = Self.statusTag
            if let detail = line.detail {
                item.submenu = NSMenu()
                item.submenu?.addItem(NSMenuItem(title: detail, action: nil, keyEquivalent: ""))
            }
            return item
        }
    }

    private func picker<Choice: Equatable>(
        _ title: String,
        _ choices: [Choice],
        selected: Choice,
        title choiceTitle: (Choice) -> String,
        choose: @escaping (Choice) -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = NSMenu()
        for choice in choices {
            item.submenu?.addItem(ActionItem(choiceTitle(choice), checked: choice == selected) { choose(choice) })
        }
        return item
    }
}

private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) {
        fatalError("ActionItem is never decoded")
    }

    @objc private func fire() {
        handler()
    }
}

extension CornerStyle {
    var title: String {
        switch self {
        case .off: "Off"
        case .small: "Small"
        case .medium: "Medium"
        case .high: "High"
        }
    }
}

extension BandColor {
    var title: String {
        switch self {
        case .black: "Black"
        case .graphite: "Graphite"
        case .silver: "Silver"
        case .white: "White"
        }
    }
}
