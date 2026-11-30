import Cocoa
import ArabiziCore

@MainActor
final class CandidatePanel {
    static let shared = CandidatePanel()

    private let panel: NSPanel
    private let effectView: NSVisualEffectView
    private let containerStack: NSStackView
    private let headerRow: NSStackView
    private let rawLatinLabel: NSTextField
    private let hintLabel: NSTextField
    private let divider: NSBox
    private let rowsStack: NSStackView

    private var onSelect: ((Int) -> Void)?
    private var rowViews: [CandidateRowView] = []

    private init() {
        let style: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 100),
            styleMask: style,
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)) + 1)
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]

        effectView = NSVisualEffectView()
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 10
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = 0.5
        effectView.layer?.borderColor = NSColor.separatorColor.cgColor

        rawLatinLabel = NSTextField(labelWithString: "")
        rawLatinLabel.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .medium)
        rawLatinLabel.textColor = .labelColor
        rawLatinLabel.lineBreakMode = .byTruncatingTail

        hintLabel = NSTextField(labelWithString: "Space · ↑↓ · Esc")
        hintLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        hintLabel.textColor = .tertiaryLabelColor
        hintLabel.alignment = .right
        hintLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        headerRow = NSStackView(views: [rawLatinLabel, hintLabel])
        headerRow.orientation = .horizontal
        headerRow.alignment = .firstBaseline
        headerRow.distribution = .fill
        headerRow.spacing = 12
        headerRow.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 5, right: 10)

        divider = NSBox()
        divider.boxType = .separator

        rowsStack = NSStackView()
        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 2
        rowsStack.edgeInsets = NSEdgeInsets(top: 4, left: 4, bottom: 5, right: 4)

        containerStack = NSStackView(views: [headerRow, divider, rowsStack])
        containerStack.orientation = .vertical
        containerStack.alignment = .leading
        containerStack.spacing = 0
        containerStack.translatesAutoresizingMaskIntoConstraints = false

        effectView.addSubview(containerStack)
        NSLayoutConstraint.activate([
            containerStack.topAnchor.constraint(equalTo: effectView.topAnchor),
            containerStack.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            containerStack.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            containerStack.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),
            headerRow.widthAnchor.constraint(equalTo: containerStack.widthAnchor),
            divider.widthAnchor.constraint(equalTo: containerStack.widthAnchor),
            rowsStack.widthAnchor.constraint(equalTo: containerStack.widthAnchor)
        ])

        panel.contentView = effectView
    }

    func show(
        rawLatin: String,
        candidates: [Candidate],
        selectedIndex: Int,
        caretRect: NSRect,
        onSelect: @escaping (Int) -> Void
    ) {
        self.onSelect = onSelect
        rawLatinLabel.stringValue = rawLatin
        effectView.layer?.borderColor = NSColor.separatorColor.cgColor

        for view in rowViews {
            rowsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        rowViews.removeAll()

        let arabicFont = NSFont(name: "GeezaPro", size: 18)
            ?? NSFont.systemFont(ofSize: 18, weight: .regular)
        let latinFont = NSFont.systemFont(ofSize: 13, weight: .regular)

        for (idx, cand) in candidates.enumerated() {
            let row = CandidateRowView(
                candidate: cand,
                index: idx,
                isSelected: idx == selectedIndex,
                arabicFont: arabicFont,
                latinFont: latinFont
            ) { [weak self] pickedIndex in
                self?.onSelect?(pickedIndex)
            }
            rowsStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor, constant: -8).isActive = true
            rowViews.append(row)
        }

        containerStack.layoutSubtreeIfNeeded()
        let fitting = containerStack.fittingSize
        let width = max(210, min(320, ceil(fitting.width)))
        let height = ceil(fitting.height)

        let origin = computeOrigin(caretRect: caretRect, panelSize: NSSize(width: width, height: height))
        panel.setFrame(NSRect(origin: origin, size: NSSize(width: width, height: height)), display: true)
        panel.orderFrontRegardless()
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func triggerSelectionForTesting(at index: Int) {
        onSelect?(index)
    }

    func hide() {
        onSelect = nil
        panel.orderOut(nil)
    }

    private func computeOrigin(caretRect: NSRect, panelSize: NSSize) -> NSPoint {
        let screens = NSScreen.screens
        let targetScreen = screens.first(where: { $0.frame.contains(caretRect.origin) })
            ?? NSScreen.main
            ?? screens.first

        guard let visible = targetScreen?.visibleFrame else {
            return NSPoint(x: caretRect.minX, y: caretRect.minY - panelSize.height - 6)
        }

        // If client failed to report a valid caret rect, fall back near the mouse pointer.
        let anchor: NSRect
        if caretRect == .zero || (caretRect.origin.x == 0 && caretRect.origin.y == 0 && caretRect.height == 0) {
            let mouse = NSEvent.mouseLocation
            anchor = NSRect(x: mouse.x, y: mouse.y - 24, width: 1, height: 20)
        } else {
            anchor = caretRect
        }

        let gap: CGFloat = 6
        var x = anchor.minX
        var y = anchor.minY - panelSize.height - gap

        // Flip above the caret if it would clip off the bottom of the screen.
        if y < visible.minY {
            y = anchor.maxY + gap
        }
        // Clamp vertically.
        if y + panelSize.height > visible.maxY {
            y = visible.maxY - panelSize.height
        }
        if y < visible.minY {
            y = visible.minY
        }

        // Clamp horizontally.
        if x + panelSize.width > visible.maxX {
            x = visible.maxX - panelSize.width
        }
        if x < visible.minX {
            x = visible.minX
        }

        return NSPoint(x: round(x), y: round(y))
    }
}

private final class CandidateRowView: NSView {
    private let index: Int
    private let isSelected: Bool
    private let onClick: (Int) -> Void
    private var isHovered = false
    private let bgLayer = CALayer()
    private var trackingAreaRef: NSTrackingArea?

    init(
        candidate: Candidate,
        index: Int,
        isSelected: Bool,
        arabicFont: NSFont,
        latinFont: NSFont,
        onClick: @escaping (Int) -> Void
    ) {
        self.index = index
        self.isSelected = isSelected
        self.onClick = onClick
        super.init(frame: .zero)

        wantsLayer = true
        bgLayer.cornerRadius = 6
        layer?.addSublayer(bgLayer)

        let label = NSTextField(labelWithString: candidate.text)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        if candidate.isLatinFallback {
            label.font = latinFont
            label.alignment = .left
            label.textColor = isSelected ? .white : .secondaryLabelColor

            let tag = NSTextField(labelWithString: "Latin")
            tag.font = NSFont.systemFont(ofSize: 10, weight: .medium)
            tag.textColor = isSelected ? NSColor.white.withAlphaComponent(0.85) : .tertiaryLabelColor
            tag.translatesAutoresizingMaskIntoConstraints = false

            addSubview(label)
            addSubview(tag)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                label.centerYAnchor.constraint(equalTo: centerYAnchor),
                tag.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
                tag.leadingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: 8),
                tag.centerYAnchor.constraint(equalTo: centerYAnchor),
                heightAnchor.constraint(equalToConstant: 26)
            ])
        } else {
            label.font = arabicFont
            label.alignment = .right
            label.baseWritingDirection = .rightToLeft
            label.textColor = isSelected ? .white : .labelColor

            addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
                label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
                label.topAnchor.constraint(equalTo: topAnchor, constant: 3),
                label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
            ])
        }

        updateBackground()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bgLayer.frame = bounds
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateBackground()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateBackground()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        onClick(index)
    }

    private func updateBackground() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if isSelected {
            bgLayer.backgroundColor = NSColor.controlAccentColor.cgColor
        } else if isHovered {
            bgLayer.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
        } else {
            bgLayer.backgroundColor = NSColor.clear.cgColor
        }
        CATransaction.commit()
    }
}
