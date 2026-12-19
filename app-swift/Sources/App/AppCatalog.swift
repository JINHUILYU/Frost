import AppKit

enum AppCatalog {
    static func includes(policy: NSApplication.ActivationPolicy, url: URL?, hasWindow: Bool) -> Bool {
        if policy == .regular { return true }
        guard policy == .accessory, let url, url.pathExtension == "app" else { return false }
        let path = url.path
        // A nested app is usually a renderer or login item. Keep it if it owns a window.
        if path.hasPrefix("/System/Library/") || path.contains("/Library/Caches/") { return false }
        if hasWindow { return true }
        return !path.contains(".app/") && (path.hasPrefix("/Applications/") ||
            path.hasPrefix(NSHomeDirectory() + "/Applications/"))
    }

    static func windowOwners() -> Set<pid_t> {
        // Include minimized windows and other Spaces. Window titles are unnecessary.
        let windows = CGWindowListCopyWindowInfo(.excludeDesktopElements, kCGNullWindowID)
            as? [[String: Any]] ?? []
        return Set(windows.compactMap { info in
            guard let layer = info[kCGWindowLayer as String] as? Int,
                  [0, Int(CGWindowLevelForKey(.floatingWindow))].contains(layer),
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  (bounds["Width"] ?? 0) > 1, (bounds["Height"] ?? 0) > 1 else { return nil }
            return info[kCGWindowOwnerPID as String] as? pid_t
        })
    }

    static func running() -> [NSRunningApplication] {
        let owners = windowOwners()
        return NSWorkspace.shared.runningApplications.filter { app in
            guard !app.isTerminated, app != .current,
                  app.bundleIdentifier != "com.frost.app" else { return false }
            return includes(policy: app.activationPolicy, url: app.bundleURL,
                            hasWindow: owners.contains(app.processIdentifier))
        }
    }
}
