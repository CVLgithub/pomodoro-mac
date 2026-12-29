import AppKit

/// Closure-backed menu item with dynamic validation and state updates.
final class CommandItem: NSMenuItem, NSMenuItemValidation {
    private let isAvailable: () -> Bool
    private let update: ((NSMenuItem) -> Void)?
    private let run: () -> Void

    init(
        _ title: String,
        key: String = "",
        modifiers: NSEvent.ModifierFlags = .command,
        when isAvailable: @escaping () -> Bool = { true },
        update: ((NSMenuItem) -> Void)? = nil,
        run: @escaping () -> Void
    ) {
        self.isAvailable = isAvailable
        self.update = update
        self.run = run
        super.init(title: title, action: #selector(runCommand), keyEquivalent: key)
        keyEquivalentModifierMask = key.isEmpty ? [] : modifiers
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        update?(menuItem)
        return isAvailable()
    }

    @objc private func runCommand() { run() }
}

extension NSMenuItem {
    static func note(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    convenience init(submenu: NSMenu) {
        self.init(title: submenu.title, action: nil, keyEquivalent: "")
        self.submenu = submenu
    }

    func setChecked(_ isChecked: Bool) {
        state = isChecked ? .on : .off
    }
}

extension NSMenu {
    convenience init(title: String, groups: [[NSMenuItem]]) {
        self.init(title: title)
        add(groups)
    }

    func add(_ groups: [[NSMenuItem]]) {
        for group in groups where !group.isEmpty {
            if numberOfItems > 0 { addItem(.separator()) }
            group.forEach { addItem($0) }
        }
    }
}
