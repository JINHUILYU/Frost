import AppKit

private let chinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true
func label(_ zh: String, _ en: String) -> String { chinese ? zh : en }

private func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
    return value
}

struct WindowChoice {
    let element: AXUIElement
    let title: String
    let detail: String
    let minimized: Bool

    static func title(app: String, raw: String, document: String, tab: String, description: String) -> String {
        let file = URL(string: document)?.lastPathComponent ?? ""
        let candidates = [raw, file, tab, description].map {
            $0.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        }
        return candidates.first { !$0.isEmpty && $0 != app && !["AXWindow", "AXStandardWindow"].contains($0) } ?? app
    }

    private static func selectedTab(_ window: AXUIElement) -> String {
        // Limit traversal to tab controls near the window, never scan document content.
        var nodes = [window]
        var budget = 24
        for _ in 0..<4 {
            var next: [AXUIElement] = []
            for node in nodes {
                guard budget > 0 else { return "" }
                budget -= 1
                let role = attribute(node, kAXRoleAttribute) as? String ?? ""
                if role == kAXTabGroupRole {
                    let tabs = attribute(node, kAXTabsAttribute) as? [AXUIElement] ?? []
                    if let tab = tabs.prefix(60).first(where: { attribute($0, kAXValueAttribute) as? Bool == true }) {
                        return attribute(tab, kAXTitleAttribute) as? String ?? ""
                    }
                }
                if [kAXWindowRole, kAXGroupRole, kAXToolbarRole, kAXSplitGroupRole].contains(role) {
                    next += (attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? []).prefix(12)
                }
            }
            nodes = next
        }
        return ""
    }

    static func read(pid: pid_t, app: String) -> [Self] {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 0.35)
        let windows = attribute(element, kAXWindowsAttribute) as? [AXUIElement] ?? []
        var result: [Self] = []
        for (index, window) in windows.enumerated() {
            AXUIElementSetMessagingTimeout(window, 0.15)
            let raw = attribute(window, kAXTitleAttribute) as? String ?? ""
            let document = attribute(window, kAXDocumentAttribute) as? String ?? ""
            var name = title(app: app, raw: raw, document: document, tab: "", description: "")
            if name == app {
                name = title(app: app, raw: raw, document: document, tab: selectedTab(window),
                             description: attribute(window, kAXDescriptionAttribute) as? String ?? "")
            }
            if name == app, let titleElement = attribute(window, kAXTitleUIElementAttribute),
               CFGetTypeID(titleElement) == AXUIElementGetTypeID() {
                let heading = titleElement as! AXUIElement
                let text = attribute(heading, kAXValueAttribute) as? String ?? attribute(heading, kAXTitleAttribute) as? String ?? ""
                name = title(app: app, raw: text, document: "", tab: "", description: "")
            }
            let minimized = attribute(window, kAXMinimizedAttribute) as? Bool == true
            var details: [String] = []
            if minimized { details.append(label("已最小化", "Minimized")) }
            if attribute(window, kAXMainAttribute) as? Bool == true { details.append(label("主窗口", "Main")) }
            if let url = URL(string: document), url.isFileURL {
                let folder = url.deletingLastPathComponent().lastPathComponent
                if !folder.isEmpty { details.append(folder) }
            }
            var size = CGSize.zero
            var point = CGPoint.zero
            if let value = attribute(window, kAXSizeAttribute), CFGetTypeID(value) == AXValueGetTypeID(),
               AXValueGetValue(value as! AXValue, .cgSize, &size) {
                details.append("\(Int(size.width)) × \(Int(size.height))")
            }
            if let value = attribute(window, kAXPositionAttribute), CFGetTypeID(value) == AXValueGetTypeID(),
               AXValueGetValue(value as! AXValue, .cgPoint, &point) {
                let center = CGPoint(x: point.x + size.width/2, y: point.y + size.height/2)
                var display: CGDirectDisplayID = 0
                var count: UInt32 = 0
                if CGGetDisplaysWithPoint(center, 1, &display, &count) == .success, count > 0 {
                    let bounds = CGDisplayBounds(display)
                    let x = (center.x - bounds.minX) / bounds.width
                    let y = (center.y - bounds.minY) / bounds.height
                    details.append(x < 0.4 ? label("左侧", "Left") : x > 0.6 ? label("右侧", "Right") :
                                   y < 0.4 ? label("上方", "Top") : y > 0.6 ? label("下方", "Bottom") : label("居中", "Center"))
                }
            }
            if name == app {
                let role = attribute(window, kAXSubroleAttribute) as? String ?? ""
                let kind: String
                switch role {
                case kAXDialogSubrole, kAXSystemDialogSubrole: kind = label("对话框", "Dialog")
                case kAXFloatingWindowSubrole: kind = label("浮动窗口", "Floating window")
                default: kind = label("窗口", "Window")
                }
                name += " · " + kind + " \(index + 1)"
            }
            result.append(Self(element: window, title: name, detail: details.joined(separator: " · "), minimized: minimized))
        }
        let counts = Dictionary(grouping: result, by: \.title)
        return result.enumerated().map { i, choice in
            guard (counts[choice.title]?.count ?? 0) > 1 else { return choice }
            return Self(element: choice.element, title: "\(choice.title)  (\(i+1))", detail: choice.detail, minimized: choice.minimized)
        }
    }

    func raise(in application: NSRunningApplication) {
        guard !application.isTerminated else { return }
        if application.isHidden { application.unhide() }
        if attribute(element, kAXMinimizedAttribute) as? Bool == true {
            AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        application.activate(options: [])
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        if AXUIElementPerformAction(element, kAXRaiseAction as CFString) != .success { NSSound.beep() }
    }
}
