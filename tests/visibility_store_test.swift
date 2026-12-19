import Foundation

@discardableResult
func assert(_ condition: @autoclosure () -> Bool, _ message: String) -> Bool {
    if condition() {
        print("PASS: \(message)")
        return true
    }
    fputs("FAIL: \(message)\n", stderr)
    exit(1)
}

@main
struct VisibilityStoreTests {
    static func main() {
        let suiteName = "Frost.VisibilityStoreTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            fputs("FAIL: cannot create UserDefaults suite\n", stderr)
            exit(1)
        }

        defaults.removePersistentDomain(forName: suiteName)
        let store = VisibilityStore(defaults: defaults)

        assert(store.hiddenBundleIDs().isEmpty, "initial hidden set is empty")
        assert(store.isVisible(bundleID: "com.apple.Safari"), "app visible by default")

        store.setVisible(false, for: "com.apple.Safari")
        assert(store.hiddenBundleIDs().contains("com.apple.Safari"), "hiding app persists hidden bundle id")
        assert(!store.isVisible(bundleID: "com.apple.Safari"), "hidden app reports invisible")

        store.setVisible(true, for: "com.apple.Safari")
        assert(!store.hiddenBundleIDs().contains("com.apple.Safari"), "showing app removes hidden bundle id")

        store.setVisible(false, for: "com.apple.Mail")
        store.reset()
        assert(store.hiddenBundleIDs().isEmpty, "reset clears hidden set")

        let nested = URL(fileURLWithPath: "/Applications/Editor.app/Contents/Helper.app")
        let tray = URL(fileURLWithPath: "/Applications/Agent Launcher.app")
        let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        assert(AppCatalog.includes(policy: .regular, url: finder, hasWindow: false), "Finder with no open windows")
        assert(AppCatalog.includes(policy: .regular, url: nil, hasWindow: false), "regular app without a bundle")
        assert(AppCatalog.includes(policy: .accessory, url: tray, hasWindow: false), "standalone menu bar app")
        assert(!AppCatalog.includes(policy: .accessory, url: nested, hasWindow: false), "background helper")
        assert(AppCatalog.includes(policy: .accessory, url: nested, hasWindow: true), "nested app with a window")
        assert(!AppCatalog.includes(policy: .prohibited, url: tray, hasWindow: true), "non-activatable process")
        func title(_ raw: String, _ doc: String = "", _ tab: String = "", _ desc: String = "") -> String {
            WindowChoice.title(app: "Editor", raw: raw, document: doc, tab: tab, description: desc)
        }
        assert(title("  Design ", "file:///draft.pdf") == "Design", "window title has priority")
        assert(title("Editor", "file:///tmp/Test%20Plan.pdf") == "Test Plan.pdf", "document replaces generic title")
        assert(title("", "", "Chapter 3", "Window") == "Chapter 3", "selected tab fallback")
        assert(title("", "", "", "Preview") == "Preview", "window description fallback")
        assert(title("  ") == "Editor", "unnamed window retains application name")
        print("All tests passed")
    }
}
