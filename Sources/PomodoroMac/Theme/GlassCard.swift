import AppKit
import PomodoroCore
import QuartzCore

/// Ambient radial glow background matching the Pomodoro mobile app's `Backdrop.tsx`.
final class AmbientBackdropView: NSView {
    var palette: PomodoroPalette = .palette(for: .nebel) {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        palette.bg.setFill()
        bounds.fill()

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let spots: [(CGPoint, CGFloat, NSColor)] = [
            (CGPoint(x: bounds.width * 0.18, y: bounds.height * 0.15), max(bounds.width, bounds.height) * 0.52, palette.glows.0),
            (CGPoint(x: bounds.width * 0.85, y: bounds.height * 0.30), max(bounds.width, bounds.height) * 0.48, palette.glows.1),
            (CGPoint(x: bounds.width * 0.45, y: bounds.height * 0.90), max(bounds.width, bounds.height) * 0.50, palette.glows.2)
        ]

        let space = CGColorSpaceCreateDeviceRGB()
        for (center, radius, color) in spots {
            let clear = color.withAlphaComponent(0)
            let colors = [color.cgColor, clear.cgColor] as CFArray
            guard let grad = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) else { continue }
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: max(1, radius), options: [])
        }
    }
}

/// Catalina-safe glass container respecting accessibility settings (`Reduce Transparency` & `Increase Contrast`).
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

    init(cornerRadius: CGFloat = 16) {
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

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintLayer.cornerRadius = cornerRadiusValue
        tintLayer.backgroundColor = useGlass ? palette.glass.cgColor : palette.sheet.cgColor
        tintLayer.borderWidth = increaseContrast ? 1.5 : 1.0
        tintLayer.borderColor = (increaseContrast ? palette.fg.withAlphaComponent(0.35) : palette.line).cgColor
        CATransaction.commit()
    }
}

/// Crisp rounded action button with hover feedback and consistent Catalina styling.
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
    var cornerRadius: CGFloat = 10 { didSet { layer?.cornerRadius = cornerRadius } }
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
        let hPad: CGFloat = titleLabel.isHidden ? 6 : 14
        let vPad: CGFloat = titleLabel.isHidden ? 6 : 8
        let stackSize = stack.fittingSize
        return NSSize(
            width: max(titleLabel.isHidden ? 26 : 44, stackSize.width + hPad * 2),
            height: max(titleLabel.isHidden ? 26 : 32, stackSize.height + vPad * 2)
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
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(titleLabel)
        addSubview(stack)

        let pad: CGFloat = title.isEmpty ? 4 : 12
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

    private func updateHorizontalPadding() {
        let pad: CGFloat = titleLabel.isHidden ? 4 : 12
        leadingPadConstraint.constant = pad
        trailingPadConstraint.constant = -pad
    }

    required init?(coder: NSCoder) { fatalError() }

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
        if inside {
            onClick?()
        }
    }

    private func applyStyle() {
        let bg: NSColor
        let fg: NSColor
        var border: NSColor = .clear

        switch style {
        case .primary:
            bg = palette.primaryBg.withAlphaComponent(isPressed ? 0.80 : (isHovered ? 0.90 : 1.0))
            fg = palette.primaryFg
        case .accent:
            bg = palette.accent.withAlphaComponent(isPressed ? 0.80 : (isHovered ? 0.90 : 1.0))
            fg = .white
        case .danger:
            bg = palette.danger.withAlphaComponent(isPressed ? 0.28 : (isHovered ? 0.22 : 0.14))
            fg = palette.danger
            border = palette.danger.withAlphaComponent(0.35)
        case .secondary:
            bg = palette.glassInner.withAlphaComponent(isPressed ? 0.85 : (isHovered ? 0.72 : (palette.isDark ? 0.14 : 0.65)))
            fg = palette.fg
            border = palette.hairline
        case .subtle:
            bg = isHovered ? palette.hairline : .clear
            fg = palette.sub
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

/// Small color dot view for tags.
final class ColorDotView: NSView {
    var dotColor: NSColor = .systemBlue { didSet { needsDisplay = true } }
    private let diameter: CGFloat

    init(diameter: CGFloat = 10, color: NSColor = .systemBlue) {
        self.diameter = diameter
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
