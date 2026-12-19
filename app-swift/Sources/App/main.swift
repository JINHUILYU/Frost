import AppKit

final class FlippedContainerView: NSView {
    override var isFlipped: Bool { true }
}

private struct ListedAppEntry {
    let app: NSRunningApplication
    let displayName: String
    let bundleID: String
    let icon: NSImage?
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSSearchFieldDelegate {
    private var search: NSSearchField?
    private var entries: [ListedAppEntry] = []

    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var settingsScrollView: NSScrollView?
    private var settingsListStack: NSStackView?
    private var controlToBundleID: [Int: String] = [:]
    private var controls: [NSButton] = []

    private let visibilityStore = VisibilityStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "●"
        item.button?.setAccessibilityLabel("Frost")
        item.button?.toolTip = "Frost"

        item.button?.sendAction(on: .leftMouseDown)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        statusItem = item
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(dismiss),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    private lazy var apps = SwitchPanel()
    private lazy var windows = SwitchPanel()
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var hoverTimer: Timer?
    private var leaveTimer: Timer?
    private var generation = 0
    private var keyboardWindows = false
    private var available = NSRect.zero
    private var targets: [SwitchRow: NSRunningApplication] = [:]

    private func dismissIfOutside(_ event: NSEvent) {
        if event.window === apps || event.window === windows { return }
        // macOS can forward a status item click through the menu bar host.
        // Only the button action should toggle the panel for that click.
        if event.type == .leftMouseDown, let button = statusItem?.button, let bar = button.window {
            let frame = bar.convertToScreen(button.convert(button.bounds, to: nil))
            if event.window === bar || frame.contains(NSEvent.mouseLocation) { return }
        }
        dismiss()
    }

    @objc private func togglePanel() {
        if apps.isVisible { dismiss(); return }
        guard let button = statusItem?.button, let bar = button.window, let screen = bar.screen else { return }
        let anchor = bar.convertToScreen(button.convert(button.bounds, to: nil))
        available = screen.visibleFrame.insetBy(dx: 5, dy: 5)
        button.title = "○"
        let hidden = visibilityStore.hiddenBundleIDs()
        let visible = discoverRunningApps().filter { !hidden.contains($0.bundleID) }
        var rows = visible.map { entry -> SwitchRow in
            let row = SwitchRow(entry.displayName, icon: entry.icon, marked: entry.app.isActive) { [weak self] in
                self?.dismiss()
                self?.openAppWindow(entry.app)
            }
            row.setAccessibilityHelp(label("悬停 1 秒或按右方向键查看窗口", "Hover for one second or press Right to view windows"))
            targets[row] = entry.app
            return row
        }
        if rows.isEmpty { rows.append(message(label("没有可显示的应用", "No apps to show"))) }
        let divider = rows.count
        rows.append(SwitchRow(label("设置…", "Settings…"), icon: NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)) { [weak self] in
            self?.dismiss()
            self?.openSettings()
        })
        rows.append(SwitchRow(label("退出 Frost", "Quit Frost"), icon: NSImage(systemSymbolName: "power", accessibilityDescription: nil)) {
            NSApp.terminate(nil)
        })
        for row in rows {
            row.entered = { [weak self, weak row] in
                guard let self, let row else { return }
                self.leaveTimer?.invalidate()
                self.keyboardWindows = false
                self.hoverTimer?.invalidate()
                if self.windows.isVisible && self.apps.selection === row { self.windows.selection = nil; return }
                if !self.windows.isVisible { self.apps.selection = row }
                else { self.deferLeave() }
                self.hoverTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self, weak row] _ in
                    guard let self, let row, self.isOver(row) else { return }
                    self.showWindows(row)
                }
            }
            row.exited = { [weak self, weak row] in
                guard let self, self.apps.selection === row else { return }
                self.hoverTimer?.invalidate()
                self.deferLeave()
            }
        }
        let top = min(available.maxY, anchor.minY - 3)
        apps.fill(rows, width: 242, maxHeight: top-available.minY, divider: divider)
        let left = min(max(available.minX,anchor.midX-121), available.maxX-242)
        apps.setFrameTopLeftPoint(NSPoint(x: left, y: top))
        apps.makeKeyAndOrderFront(nil)
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown,.rightMouseDown,.otherMouseDown]) { [weak self] event in
            self?.dismissIfOutside(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown,.rightMouseDown,.keyDown,.scrollWheel]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown { return self.handleKey(event) ? nil : event }
            if event.type == .scrollWheel {
                if event.window === self.apps { self.closeWindows() }
            } else {
                self.dismissIfOutside(event)
            }
            return event
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let panel = keyboardWindows ? windows : apps
        switch event.keyCode {
        case 53: dismiss()
        case 123: closeWindows()
        case 124:
            if let row = apps.selection { showWindows(row, keyboard: true) }
        case 125, 126:
            if !keyboardWindows { closeWindows() }
            panel.step(event.keyCode == 125 ? 1 : -1)
        case 36, 76, 49: panel.selection?.actionBlock()
        default:
            guard event.modifierFlags.contains(.command) else { return false }
            switch event.charactersIgnoringModifiers {
            case ",": dismiss(); openSettings()
            case "q": NSApp.terminate(nil)
            default: return false
            }
        }
        return true
    }

    private func isOver(_ row: SwitchRow) -> Bool {
        let point = apps.convertPoint(fromScreen: NSEvent.mouseLocation)
        return row.visibleRect.contains(row.convert(point, from: nil))
    }

    private func deferLeave() {
        leaveTimer?.invalidate()
        leaveTimer = Timer.scheduledTimer(withTimeInterval: 0.32, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.windows.isVisible && self.windows.frame.contains(NSEvent.mouseLocation) { return }
            let next = self.apps.rows.first(where: self.isOver)
            if next !== self.apps.selection {
                self.closeWindows(cancelHover: false)
                self.apps.selection = next
            }
        }
    }

    private func message(_ title: String) -> SwitchRow {
        let row = SwitchRow(title) {}
        row.isEnabled = false
        return row
    }

    private func showWindows(_ row: SwitchRow, keyboard: Bool = false) {
        guard let app = targets[row], !app.isTerminated else { return }
        closeWindows()
        apps.selection = row
        keyboardWindows = keyboard
        guard AXIsProcessTrusted() else {
            present([message(label("查看窗口需要辅助功能权限", "Accessibility access required")),
                     SwitchRow(label("打开系统权限设置…", "Open Privacy Settings…")) { [weak self] in
                         self?.dismiss(); self?.requestAccess()
                     },
                     SwitchRow(label("在访达中显示 Frost", "Show Frost in Finder")) { [weak self] in
                         self?.dismiss(); self?.revealApp()
                     }], by: row)
            return
        }
        present([message(label("正在读取窗口…", "Loading windows…"))], by: row)
        let token = generation
        let pid = app.processIdentifier
        let name = app.localizedName ?? ""
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let choices = WindowChoice.read(pid: pid, app: name)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == token, self.apps.isVisible else { return }
                var rows = choices.map { choice in
                    let icon = NSImage(systemSymbolName: choice.minimized ? "minus.square" : "macwindow", accessibilityDescription: nil)
                    let item = SwitchRow(choice.title, icon: icon, detail: choice.detail, height: 44) { [weak self] in
                        self?.dismiss()
                        choice.raise(in: app)
                    }
                    item.toolTip = choice.title
                    return item
                }
                if rows.isEmpty { rows.append(self.message(label("没有可访问的窗口", "No accessible windows"))) }
                self.present(rows, by: row)
            }
        }
    }

    private func present(_ rows: [SwitchRow], by anchor: SwitchRow) {
        for row in rows {
            row.entered = { [weak self, weak row] in
                self?.leaveTimer?.invalidate()
                self?.hoverTimer?.invalidate()
                self?.windows.selection = row
                self?.keyboardWindows = true
            }
            row.exited = { [weak self] in self?.deferLeave() }
        }
        let width = min(390, max(available.maxX-apps.frame.maxX, apps.frame.minX-available.minX))
        windows.fill(rows, width: width, maxHeight: available.height)
        let x = apps.frame.maxX+width <= available.maxX ? apps.frame.maxX : apps.frame.minX-width
        let top = apps.convertToScreen(anchor.convert(anchor.bounds, to: nil)).maxY+6
        windows.setFrameTopLeftPoint(NSPoint(x: x, y: min(available.maxY,max(top,available.minY+windows.frame.height))))
        if windows.parent == nil { apps.addChildWindow(windows, ordered: .above) }
        windows.orderFront(nil)
        if keyboardWindows { windows.step(1) }
    }

    private func closeWindows(cancelHover: Bool = true) {
        generation += 1
        keyboardWindows = false
        if cancelHover { hoverTimer?.invalidate() }
        leaveTimer?.invalidate()
        if windows.parent != nil { apps.removeChildWindow(windows) }
        windows.orderOut(nil)
    }

    @objc private func dismiss() {
        guard apps.isVisible else { return }
        if let monitor = globalMonitor { NSEvent.removeMonitor(monitor); globalMonitor = nil }
        if let monitor = localMonitor { NSEvent.removeMonitor(monitor); localMonitor = nil }
        closeWindows()
        apps.orderOut(nil)
        targets.removeAll()
        statusItem?.button?.title = "●"
    }

    @objc private func openSettings() {
        // Let the switcher relinquish focus before activating Settings.
        DispatchQueue.main.async { [weak self] in
            self?.presentSettingsWindow()
        }
    }

    private func presentSettingsWindow() {
        if let window = settingsWindow,
           window.contentView != nil {
            entries = discoverRunningApps()
            reloadSettingsRows()
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = label("Frost 设置", "Frost Settings")
        window.contentMinSize = NSSize(width: 340, height: 430)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()

        let root = NSStackView()
        root.translatesAutoresizingMaskIntoConstraints = false
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 12

        let field = NSSearchField()
        field.placeholderString = label("搜索正在运行的应用", "Search running apps")
        field.delegate = self
        search = field
        root.addArrangedSubview(field)

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        settingsScrollView = scrollView

        let listStack = NSStackView()
        listStack.translatesAutoresizingMaskIntoConstraints = false
        listStack.orientation = .vertical
        listStack.alignment = .leading
        listStack.spacing = 8
        listStack.setHuggingPriority(.required, for: .vertical)
        listStack.setContentCompressionResistancePriority(.required, for: .vertical)
        settingsListStack = listStack

        let documentView = FlippedContainerView()
        documentView.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(listStack)
        NSLayoutConstraint.activate([
            listStack.topAnchor.constraint(equalTo: documentView.topAnchor, constant: 8),
            listStack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor, constant: 8),
            listStack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor, constant: -8),
            listStack.bottomAnchor.constraint(equalTo: documentView.bottomAnchor, constant: -8),
            listStack.widthAnchor.constraint(equalTo: documentView.widthAnchor, constant: -16)
        ])
        scrollView.documentView = documentView
        documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor).isActive = true
        root.addArrangedSubview(scrollView)

        let content = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: content.topAnchor, constant: 14),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),
            field.widthAnchor.constraint(equalTo: root.widthAnchor),
            scrollView.widthAnchor.constraint(equalTo: root.widthAnchor),
            scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 360)
        ])

        window.contentView = content
        settingsWindow = window
        entries = discoverRunningApps()
        reloadSettingsRows()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        guard let win = notification.object as? NSWindow,
              win === settingsWindow else {
            return
        }

        // Prevent stale UI references from being reused on next Settings open.
        settingsWindow = nil
        entries = []
        search = nil
        settingsScrollView = nil
        settingsListStack = nil
        controlToBundleID.removeAll()
        controls.removeAll()
    }

    func controlTextDidChange(_ notification: Notification) {
        reloadSettingsRows()
    }

    private func reloadSettingsRows() {
        guard let stack = settingsListStack else {
            return
        }

        controlToBundleID.removeAll()
        controls.removeAll()
        for subview in stack.arrangedSubviews {
            stack.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }

        let query = search?.stringValue.trimmingCharacters(in: .whitespaces) ?? ""
        let matches = entries.filter {
            query.isEmpty || $0.displayName.localizedStandardContains(query) || $0.bundleID.localizedStandardContains(query)
        }
        if matches.isEmpty {
            stack.addArrangedSubview(NSTextField(labelWithString: label("没有可显示的应用", "No apps to show")))
            return
        }

        for entry in matches {
            let row = makeSettingsRow(for: entry)
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        scrollSettingsToTop()
    }

    private func scrollSettingsToTop() {
        guard let scrollView = settingsScrollView else {
            return
        }

        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 0))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func makeSettingsRow(for entry: ListedAppEntry) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8

        let icon = NSImageView()
        icon.image = entry.icon
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 18).isActive = true
        row.addArrangedSubview(icon)

        let name = NSTextField(labelWithString: entry.displayName)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        name.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(name)

        name.lineBreakMode = .byTruncatingTail
        name.toolTip = entry.bundleID
        let checkbox = NSButton(checkboxWithTitle: label("在列表中显示", "Show in list"), target: self, action: #selector(toggleVisibility(_:)))
        checkbox.setContentCompressionResistancePriority(.required, for: .horizontal)
        checkbox.state = visibilityStore.isVisible(bundleID: entry.bundleID) ? .on : .off
        checkbox.tag = controls.count
        controls.append(checkbox)
        controlToBundleID[checkbox.tag] = entry.bundleID

        row.addArrangedSubview(checkbox)
        return row
    }

    @objc private func toggleVisibility(_ sender: NSButton) {
        guard let bundleID = controlToBundleID[sender.tag] else {
            return
        }

        visibilityStore.setVisible(sender.state == .on, for: bundleID)
        for control in controls where controlToBundleID[control.tag] == bundleID {
            control.state = sender.state
        }
    }

    @objc private func requestAccess() {
        // macOS may suppress a repeated AX permission prompt. Open the pane directly.
        DispatchQueue.main.async {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
               NSWorkspace.shared.open(url) { return }
            let alert = NSAlert()
            alert.messageText = label("无法打开辅助功能设置", "Could not open Accessibility settings")
            alert.informativeText = label("请在系统设置的隐私与安全页面为 Frost 授予辅助功能权限。",
                                          "Enable Frost in System Settings → Privacy & Security → Accessibility.")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    private func openAppWindow(_ target: NSRunningApplication) {
        // Close the switcher before handing focus to Launch Services.
        DispatchQueue.main.async {
            guard !target.isTerminated else { NSSound.beep(); return }
            // Launch Services cannot select a particular instance at the same URL.
            let multiple = target.bundleIdentifier.map { id in
                NSRunningApplication.runningApplications(withBundleIdentifier: id)
                    .contains { !$0.isTerminated && $0 != target && $0.bundleURL == target.bundleURL }
            } ?? false
            guard !multiple, let url = target.bundleURL, url.pathExtension == "app" else {
                Self.activate(target)
                return
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = false
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                if error != nil { DispatchQueue.main.async { Self.activate(target) } }
            }
        }
    }

    private static func activate(_ app: NSRunningApplication) {
        if app.isHidden { app.unhide() }
        if !app.activate(options: [.activateAllWindows]) { NSSound.beep() }
    }

    private func discoverRunningApps() -> [ListedAppEntry] {
        let apps = AppCatalog.running()
        let names = Dictionary(grouping: apps, by: { $0.localizedName ?? "" })
        let groups = Dictionary(grouping: apps) { $0.bundleIdentifier ?? $0.bundleURL?.path ?? "pid-\($0.processIdentifier)" }
        return groups.flatMap { key, instances in
            instances.map { app in
                var name = app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? key
                if instances.count > 1 {
                    name += " (\(app.processIdentifier))"
                } else if (names[name]?.count ?? 0) > 1 {
                    let file = app.bundleURL?.deletingPathExtension().lastPathComponent ?? key
                    name += " · " + (file == name ? key : file)
                }
                let icon = app.icon?.copy() as? NSImage
                icon?.size = NSSize(width: 16, height: 16)
                return ListedAppEntry(app: app, displayName: name, bundleID: key, icon: icon)
            }
        }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
