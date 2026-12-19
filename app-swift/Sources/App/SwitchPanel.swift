import AppKit

final class SwitchRow: NSButton {
    var entered: (() -> Void)?
    var exited: (() -> Void)?
    var actionBlock: () -> Void
    var selected = false { didSet { if selected != oldValue { updateStyle() } } }
    private let heading: NSTextField
    private let subtitle: NSTextField
    private let leading: NSImageView

    init(_ name: String, icon: NSImage? = nil, detail: String = "", height: CGFloat = 26,
         marked: Bool = false, action: @escaping () -> Void) {
        actionBlock = action
        heading = NSTextField(labelWithString: name)
        subtitle = NSTextField(labelWithString: detail)
        leading = NSImageView()
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: height))
        isBordered = false
        title = ""
        setButtonType(.momentaryChange)
        focusRingType = .none
        target = self
        self.action = #selector(runAction)
        setAccessibilityLabel([name, detail].filter { !$0.isEmpty }.joined(separator: ", "))
        wantsLayer = true
        layer?.cornerRadius = 6
        leading.image = icon
        leading.frame = NSRect(x: 9, y: (height-17)/2, width: 17, height: 17)
        addSubview(leading)
        heading.font = .systemFont(ofSize: 13, weight: marked ? .semibold : .regular)
        subtitle.font = .systemFont(ofSize: 11)
        let offset: CGFloat = icon == nil ? 10 : 32
        for field in [heading, subtitle] {
            field.lineBreakMode = .byTruncatingMiddle
            field.autoresizingMask = [.width]
            field.frame = NSRect(x: offset, y: field === heading ? (detail.isEmpty ? (height-17)/2 : 5) : height-20,
                                 width: frame.width-offset-(marked ? 28 : 10), height: field === heading ? 17 : 15)
            addSubview(field)
        }
        if marked {
            let mark = NSImageView()
            mark.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: label("当前应用", "Active"))
            mark.frame = NSRect(x: frame.width-23, y: (height-14)/2, width: 14, height: 14)
            mark.autoresizingMask = [.minXMargin]
            addSubview(mark)
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways,.mouseEnteredAndExited,.inVisibleRect], owner: self))
        updateStyle()
    }

    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseEntered(with event: NSEvent) { entered?() }
    override func mouseExited(with event: NSEvent) { exited?() }
    @objc private func runAction() { actionBlock() }

    private func updateStyle() {
        layer?.backgroundColor = selected ? NSColor.selectedContentBackgroundColor.cgColor : nil
        heading.textColor = selected ? .white : .labelColor
        subtitle.textColor = selected ? .white : .secondaryLabelColor
        leading.contentTintColor = selected && leading.image?.isTemplate == true ? .white : nil
    }
}

final class SwitchPanel: NSPanel {
    private let scroll = NSScrollView()
    private let document = FlippedContainerView()
    private(set) var rows: [SwitchRow] = []
    var selection: SwitchRow? {
        didSet {
            if oldValue !== selection {
                oldValue?.selected = false
                selection?.selected = true
            }
        }
    }
    override var canBecomeKey: Bool { true }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        let glass = NSVisualEffectView()
        glass.material = .menu
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 12
        glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 1
        glass.layer?.borderColor = NSColor.separatorColor.cgColor
        contentView = glass
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = document
        glass.addSubview(scroll)
    }

    func fill(_ items: [SwitchRow], width: CGFloat, maxHeight: CGFloat, divider: Int? = nil) {
        selection = nil
        rows = items
        document.subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 0
        for (index, row) in items.enumerated() {
            if index == divider {
                let line = NSBox(frame: NSRect(x: 6, y: y+4, width: width-24, height: 1))
                line.boxType = .separator
                document.addSubview(line)
                y += 9
            }
            row.frame = NSRect(x: 0, y: y, width: width-12, height: row.frame.height)
            document.addSubview(row)
            y += row.frame.height
        }
        let height = min(y+12, maxHeight)
        setContentSize(NSSize(width: width, height: height))
        scroll.frame = NSRect(x: 6, y: 6, width: width-12, height: height-12)
        document.frame = NSRect(x: 0, y: 0, width: width-12, height: y)
        document.scroll(.zero)
    }

    func step(_ delta: Int) {
        let enabled = rows.filter(\.isEnabled)
        guard !enabled.isEmpty else { return }
        let index = enabled.firstIndex { $0 === selection } ?? (delta > 0 ? -1 : 0)
        selection = enabled[(index+delta+enabled.count) % enabled.count]
        if let row = selection { row.scrollToVisible(row.bounds) }
    }
}
