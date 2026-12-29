import AppKit
import PomodoroCore
import QuartzCore

/// Exact 1:1 port of the Web App's `Backdrop.tsx`:
/// Three soft radial light glows behind the entire screen that give the glass surfaces depth to refract.
final class AmbientBackdropView: NSView {
    var palette: PomodoroPalette = .palette(for: .nebel) {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        palette.bg.setFill()
        bounds.fill()

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        // Positioned proportionally like Backdrop.tsx (top-left, mid-left, bottom-right)
        let spots: [(CGPoint, CGFloat, NSColor)] = [
            (CGPoint(x: 200, y: 260), 280, palette.glows.0),
            (CGPoint(x: 40, y: bounds.height * 0.62), 260, palette.glows.1),
            (CGPoint(x: bounds.width - 30, y: bounds.height * 0.72), 250, palette.glows.2)
        ]

        let space = CGColorSpaceCreateDeviceRGB()
        for (center, radius, color) in spots {
            let clear = color.withAlphaComponent(0)
            let colors = [color.cgColor, clear.cgColor] as CFArray
            guard let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.72]) else { continue }
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: max(1, radius), options: [])
        }
    }
}

/// Web App `Glass` surface (`radius`, subtle 1px `palette.line` border, translucent frosted backdrop + soft light shadow).
final class GlassCardView: NSView {
    private let effectView = NSVisualEffectView()
    private let tintLayer = CALayer()
    private var cornerRadiusValue: CGFloat

    var palette: PomodoroPalette = .palette(for: .nebel) {
        didSet { applyStyle() }
    }

    var isGlassEnabled: Bool = true {
        didSet { applyStyle() }
    }

    var customTint: NSColor? = nil {
        didSet { applyStyle() }
    }

    init(cornerRadius: CGFloat = 26) {
        self.cornerRadiusValue = cornerRadius
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false

        effectView.translatesAutoresizingMaskIntoConstraints = false
        effectView.blendingMode = .withinWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = cornerRadius
        effectView.layer?.masksToBounds = true
        addSubview(effectView)

        NSLayoutConstraint.activate([
            effectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: trailingAnchor),
            effectView.topAnchor.constraint(equalTo: topAnchor),
            effectView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        tintLayer.cornerRadius = cornerRadius
        layer?.addSublayer(tintLayer)
        applyStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintLayer.frame = bounds
        CATransaction.commit()
    }

    private func applyStyle() {
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let useGlass = isGlassEnabled && !reduceTransparency && !increaseContrast

        effectView.isHidden = !useGlass
        effectView.material = .hudWindow
        effectView.appearance = NSAppearance(named: palette.isDark ? .darkAqua : .aqua)

        let fill = customTint ?? (useGlass ? palette.glass : palette.sheet)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintLayer.cornerRadius = cornerRadiusValue
        tintLayer.backgroundColor = fill.cgColor
        tintLayer.borderWidth = increaseContrast ? 1.5 : 1.0
        tintLayer.borderColor = (increaseContrast ? palette.fg.withAlphaComponent(0.35) : palette.line).cgColor
        if !palette.isDark {
            layer?.shadowColor = NSColor(srgbRed: 20/255, green: 25/255, blue: 40/255, alpha: 1).cgColor
            layer?.shadowOpacity = 0.10
            layer?.shadowRadius = 10
            layer?.shadowOffset = CGSize(width: 0, height: -4)
        } else {
            layer?.shadowOpacity = 0
        }
        CATransaction.commit()
    }
}

/// Web App `Segmented` control (`Glass(radius: 22)` container with `primaryBg`/`primaryFg` selected pill).
final class WebSegmentedControl: NSView {
    private let card = GlassCardView(cornerRadius: 22)
    private let stack = NSStackView()
    private var buttons: [PillButton] = []

    var selectedIndex: Int = 0 { didSet { updateSelection() } }
    var palette: PomodoroPalette = .palette(for: .nebel) { didSet { applyStyle() } }
    var isGlassEnabled: Bool = true { didSet { applyStyle() } }
    var onSelect: ((Int) -> Void)?

    init(labels: [String]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        stack.orientation = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 44),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -4)
        ])

        for (idx, label) in labels.enumerated() {
            let btn = PillButton(title: label, style: .subtle) { [weak self] in
                guard let self = self else { return }
                self.selectedIndex = idx
                self.onSelect?(idx)
            }
            btn.cornerRadius = 18
            btn.allowsHorizontalExpansion = true
            buttons.append(btn)
            stack.addArrangedSubview(btn)
        }
        applyStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func applyStyle() {
        card.palette = palette
        card.isGlassEnabled = isGlassEnabled
        updateSelection()
    }

    private func updateSelection() {
        for (i, btn) in buttons.enumerated() {
            btn.palette = palette
            btn.style = (i == selectedIndex) ? .primary : .subtle
        }
    }
}

/// Web App `TodayCapsule`: Glass pill (`height: 44`, `radius: 22`) showing today's focus time
/// with symmetric progress border running around the pill outline from 12 o'clock.
final class TodayCapsuleView: NSView {
    private let card = GlassCardView(cornerRadius: 22)
    private let label = NSTextField(labelWithString: "Heute 0 Min.")
    private let outlineView = CapsuleProgressOutlineView()

    var palette: PomodoroPalette = .palette(for: .nebel) { didSet { refreshVisuals() } }
    var isGlassEnabled: Bool = true { didSet { refreshVisuals() } }
    var todayMinutes: Int = 0 { didSet { refreshVisuals() } }
    var goalHours: Double? = nil { didSet { refreshVisuals() } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        label.font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        label.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(label)

        outlineView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(outlineView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            label.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            outlineView.leadingAnchor.constraint(equalTo: leadingAnchor),
            outlineView.trailingAnchor.constraint(equalTo: trailingAnchor),
            outlineView.topAnchor.constraint(equalTo: topAnchor),
            outlineView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        refreshVisuals()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func refreshVisuals() {
        card.palette = palette
        card.isGlassEnabled = isGlassEnabled
        label.textColor = palette.fg

        if let goal = goalHours, goal > 0 {
            let goalMin = Int((goal * 60).rounded())
            label.stringValue = "Heute \(PomodoroDate.formatHoursClock(todayMinutes))"
            outlineView.isHidden = false
            outlineView.progress = min(1.0, Double(todayMinutes) / Double(max(1, goalMin)))
            outlineView.strokeColor = todayMinutes >= goalMin ? palette.success : palette.fg
            outlineView.trackColor = palette.hairline
        } else {
            label.stringValue = "Heute \(PomodoroDate.formatMinutesLong(todayMinutes))"
            outlineView.isHidden = true
        }
    }
}

private final class CapsuleProgressOutlineView: NSView {
    var progress: Double = 0 { didSet { needsDisplay = true } }
    var strokeColor: NSColor = .labelColor { didSet { needsDisplay = true } }
    var trackColor: NSColor = .separatorColor { didSet { needsDisplay = true } }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let lw: CGFloat = 2.5
        let rect = bounds.insetBy(dx: lw / 2, dy: lw / 2)
        guard rect.width > 4, rect.height > 4 else { return }
        let r = rect.height / 2

        // Full pill track
        let track = NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r)
        track.lineWidth = lw
        trackColor.setStroke()
        track.stroke()

        let p = min(1.0, max(0.0, progress))
        guard p > 0.005 else { return }

        // Symmetric path from top-center clockwise & counter-clockwise to bottom-center
        let straightHalf = max(0, (rect.width - 2 * r) / 2)
        let arcLen = CGFloat.pi * r
        let halfPerim = straightHalf + arcLen + straightHalf
        let targetLen = CGFloat(p) * halfPerim

        func drawHalf(sign: CGFloat) {
            let path = NSBezierPath()
            let midX = rect.midX
            let topY = rect.maxY
            let botY = rect.minY
            let centerArcX = sign > 0 ? (rect.maxX - r) : (rect.minX + r)
            let centerArcY = rect.midY

            path.move(to: NSPoint(x: midX, y: topY))
            var rem = targetLen

            // Top straight half
            let s1 = min(rem, straightHalf)
            path.line(to: NSPoint(x: midX + sign * s1, y: topY))
            rem -= s1

            // Semicircle end cap
            if rem > 0 {
                let a = min(rem, arcLen)
                let deg = (a / arcLen) * 180.0
                if sign > 0 {
                    path.appendArc(withCenter: NSPoint(x: centerArcX, y: centerArcY), radius: r, startAngle: 90, endAngle: 90 - deg, clockwise: true)
                } else {
                    path.appendArc(withCenter: NSPoint(x: centerArcX, y: centerArcY), radius: r, startAngle: 90, endAngle: 90 + deg, clockwise: false)
                }
                rem -= a
            }

            // Bottom straight half
            if rem > 0 {
                let s2 = min(rem, straightHalf)
                path.line(to: NSPoint(x: centerArcX - sign * s2, y: botY))
            }

            path.lineWidth = lw
            path.lineCapStyle = .round
            strokeColor.withAlphaComponent(0.75).setStroke()
            path.stroke()
        }

        drawHalf(sign: 1)
        drawHalf(sign: -1)
    }
}

/// Web App `GlassTabBar`: Floating bottom pill (`radius: 32`, `height: 64`) with 4 main tabs
/// (Stoppuhr, Timer, Aufgaben, Statistik) + detached 64×64 circular Settings button on the right!
final class GlassTabBarView: NSView {
    private let barCard = GlassCardView(cornerRadius: 32)
    private let tabsStack = NSStackView()
    private let detachedCard = GlassCardView(cornerRadius: 32)
    private var tabButtons: [SidebarDestination: TabItemButton] = [:]
    private var settingsButton: TabItemButton!

    var selected: SidebarDestination = .timer { didSet { refresh() } }
    var palette: PomodoroPalette = .palette(for: .nebel) { didSet { refresh() } }
    var isGlassEnabled: Bool = true { didSet { refresh() } }
    var onSelect: ((SidebarDestination) -> Void)?

    private let mainTabs: [SidebarDestination] = [.stopwatch, .timer, .tasks, .stats]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        barCard.translatesAutoresizingMaskIntoConstraints = false
        detachedCard.translatesAutoresizingMaskIntoConstraints = false
        addSubview(barCard)
        addSubview(detachedCard)

        tabsStack.orientation = .horizontal
        tabsStack.distribution = .fillEqually
        tabsStack.spacing = 2
        tabsStack.translatesAutoresizingMaskIntoConstraints = false
        barCard.addSubview(tabsStack)

        for dest in mainTabs {
            let item = TabItemButton(title: dest.title, icon: VectorIcons.icon(dest.icon, size: 22), showLabel: true) { [weak self] in
                self?.onSelect?(dest)
            }
            tabButtons[dest] = item
            tabsStack.addArrangedSubview(item)
        }

        settingsButton = TabItemButton(title: "", icon: VectorIcons.icon(.settings, size: 22), showLabel: false) { [weak self] in
            self?.onSelect?(.settings)
        }
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        detachedCard.addSubview(settingsButton)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 64),
            barCard.leadingAnchor.constraint(equalTo: leadingAnchor),
            barCard.topAnchor.constraint(equalTo: topAnchor),
            barCard.bottomAnchor.constraint(equalTo: bottomAnchor),
            barCard.trailingAnchor.constraint(equalTo: detachedCard.leadingAnchor, constant: -10),

            tabsStack.leadingAnchor.constraint(equalTo: barCard.leadingAnchor, constant: 4),
            tabsStack.trailingAnchor.constraint(equalTo: barCard.trailingAnchor, constant: -4),
            tabsStack.topAnchor.constraint(equalTo: barCard.topAnchor, constant: 4),
            tabsStack.bottomAnchor.constraint(equalTo: barCard.bottomAnchor, constant: -4),

            detachedCard.trailingAnchor.constraint(equalTo: trailingAnchor),
            detachedCard.topAnchor.constraint(equalTo: topAnchor),
            detachedCard.bottomAnchor.constraint(equalTo: bottomAnchor),
            detachedCard.widthAnchor.constraint(equalToConstant: 64),

            settingsButton.leadingAnchor.constraint(equalTo: detachedCard.leadingAnchor),
            settingsButton.trailingAnchor.constraint(equalTo: detachedCard.trailingAnchor),
            settingsButton.topAnchor.constraint(equalTo: detachedCard.topAnchor),
            settingsButton.bottomAnchor.constraint(equalTo: detachedCard.bottomAnchor)
        ])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        barCard.palette = palette
        barCard.isGlassEnabled = isGlassEnabled

        let settingsActive = (selected == .settings)
        detachedCard.palette = palette
        detachedCard.isGlassEnabled = isGlassEnabled
        detachedCard.customTint = settingsActive ? palette.primaryBg : nil

        for (dest, btn) in tabButtons {
            let active = (dest == selected)
            btn.update(
                palette: palette,
                isActive: active,
                pillColor: active ? palette.track : .clear,
                tintColor: active ? palette.fg : palette.sub
            )
        }
        settingsButton.update(
            palette: palette,
            isActive: settingsActive,
            pillColor: .clear,
            tintColor: settingsActive ? palette.primaryFg : palette.sub
        )
    }
}

private final class TabItemButton: NSControl {
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let onClick: () -> Void
    private let showLabel: Bool

    init(title: String, icon: NSImage, showLabel: Bool, onClick: @escaping () -> Void) {
        self.showLabel = showLabel
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 28

        iconView.image = icon
        iconView.imageScaling = .scaleNone
        label.stringValue = title
        label.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        label.alignment = .center
        label.isHidden = !showLabel

        let stack = NSStackView(views: showLabel ? [iconView, label] : [iconView])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(title.isEmpty ? "Einstellungen" : title)
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(palette: PomodoroPalette, isActive: Bool, pillColor: NSColor, tintColor: NSColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = pillColor.cgColor
        CATransaction.commit()
        iconView.contentTintColor = tintColor
        label.textColor = tintColor
        label.font = NSFont.systemFont(ofSize: 10, weight: isActive ? .bold : .semibold)
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick()
        }
    }
}

/// Crisp rounded action button matching the Web App (`PrimaryControl`, `RoundControl`, `CircleButton`, pills).
final class PillButton: NSControl {
    enum Style {
        case primary
        case secondary
        case accent
        case danger
        case subtle
    }

    private let titleLabel = NSTextField(labelWithString: "")
    private let iconView = NSImageView()
    private let stack = NSStackView()
    private var leadingPadConstraint: NSLayoutConstraint!
    private var trailingPadConstraint: NSLayoutConstraint!
    private var tracking: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false

    var style: Style = .secondary { didSet { applyStyle() } }
    var palette: PomodoroPalette = .palette(for: .nebel) { didSet { applyStyle() } }
    var cornerRadius: CGFloat = 18 { didSet { layer?.cornerRadius = cornerRadius } }
    override var font: NSFont? {
        get { titleLabel.font }
        set {
            titleLabel.font = newValue ?? PomodoroTypography.bodyMedium
            invalidateIntrinsicContentSize()
        }
    }
    var allowsHorizontalExpansion: Bool = false {
        didSet {
            setContentHuggingPriority(allowsHorizontalExpansion ? NSLayoutConstraint.Priority(1) : .required, for: .horizontal)
        }
    }
    var onClick: (() -> Void)?

    var titleText: String {
        get { titleLabel.stringValue }
        set {
            titleLabel.stringValue = newValue
            titleLabel.isHidden = newValue.isEmpty
            updateHorizontalPadding()
            setAccessibilityLabel(newValue)
            invalidateIntrinsicContentSize()
        }
    }

    var icon: NSImage? {
        get { iconView.image }
        set {
            iconView.image = newValue
            iconView.isHidden = newValue == nil
            updateHorizontalPadding()
            invalidateIntrinsicContentSize()
        }
    }

    override var isEnabled: Bool {
        didSet {
            alphaValue = isEnabled ? 1.0 : 0.45
            applyStyle()
        }
    }

    override var intrinsicContentSize: NSSize {
        let hPad: CGFloat = titleLabel.isHidden ? 6 : 16
        let vPad: CGFloat = titleLabel.isHidden ? 6 : 8
        let stackSize = stack.fittingSize
        return NSSize(
            width: max(titleLabel.isHidden ? 28 : 44, stackSize.width + hPad * 2),
            height: max(titleLabel.isHidden ? 28 : 36, stackSize.height + vPad * 2)
        )
    }

    init(title: String = "", icon: NSImage? = nil, style: Style = .secondary, onClick: (() -> Void)? = nil) {
        self.style = style
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius

        titleLabel.font = PomodoroTypography.bodyMedium
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.stringValue = title
        titleLabel.isHidden = title.isEmpty
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)

        iconView.image = icon
        iconView.isHidden = icon == nil
        iconView.imageScaling = .scaleNone
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)

        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(titleLabel)
        addSubview(stack)

        let pad: CGFloat = title.isEmpty ? 4 : 14
        leadingPadConstraint = stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: pad)
        trailingPadConstraint = stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -pad)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            leadingPadConstraint,
            trailingPadConstraint
        ])

        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        applyStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func updateHorizontalPadding() {
        let pad: CGFloat = titleLabel.isHidden ? 4 : 14
        leadingPadConstraint.constant = pad
        trailingPadConstraint.constant = -pad
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = tracking { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        applyStyle()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
        applyStyle()
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressed = true
        applyStyle()
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabled else { return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        applyStyle()
        if inside { onClick?() }
    }

    private func applyStyle() {
        let bg: NSColor
        let fg: NSColor
        var border: NSColor = .clear

        switch style {
        case .primary, .accent:
            bg = palette.primaryBg.withAlphaComponent(isPressed ? 0.80 : (isHovered ? 0.90 : 1.0))
            fg = palette.primaryFg
        case .danger:
            bg = palette.danger.withAlphaComponent(isPressed ? 0.28 : (isHovered ? 0.22 : 0.14))
            fg = palette.danger
            border = palette.danger.withAlphaComponent(0.35)
        case .secondary:
            bg = palette.glassInner.withAlphaComponent(isPressed ? 0.85 : (isHovered ? (palette.isDark ? 0.18 : 0.78) : (palette.isDark ? 0.11 : 0.58)))
            fg = palette.fg
            border = palette.line
        case .subtle:
            bg = isHovered ? palette.hairline : .clear
            fg = palette.fg
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = bg.cgColor
        layer?.borderColor = border.cgColor
        layer?.borderWidth = border == .clear ? 0 : 1
        layer?.cornerRadius = cornerRadius
        CATransaction.commit()

        titleLabel.textColor = fg
        iconView.contentTintColor = fg
    }
}

/// Small color dot view for tags and status indicators.
final class ColorDotView: NSView {
    var dotColor: NSColor = .systemBlue { didSet { needsDisplay = true } }

    init(diameter: CGFloat = 10, color: NSColor = .systemBlue) {
        self.dotColor = color
        super.init(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        dotColor.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }
}
