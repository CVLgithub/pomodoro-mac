import AppKit
import PomodoroCore

/// Catalina-compatible (macOS 10.15+) vector icons drawn with CoreGraphics (zero SF Symbols).
enum VectorIcons {
    enum Name: CaseIterable {
        case tomato
        case timer
        case stopwatch
        case tasks
        case calendar
        case stats
        case settings
        case play
        case pause
        case stop
        case reset
        case plus
        case minus
        case skip
        case check
        case circle
        case sync
        case tag
        case trash
        case edit
        case chevronLeft
        case chevronRight
        case chevronDown
        case chevronUp
        case openWindow
        case bell
        case menuBar
        case demo
        case copy
        case restore
    }

    private struct CacheKey: Hashable {
        let name: Name
        let size: CGFloat
        let template: Bool
    }

    private static var cache: [CacheKey: NSImage] = [:]
    private static var ringCache: [String: NSImage] = [:]

    static func icon(_ name: Name, size: CGFloat = 16, template: Bool = true) -> NSImage {
        let key = CacheKey(name: name, size: size, template: template)
        if Thread.isMainThread, let cached = cache[key] { return cached }
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            let scale = size / 16.0
            ctx.scaleBy(x: scale, y: scale)
            NSColor.labelColor.setStroke()
            NSColor.labelColor.setFill()
            drawIcon(name, lineWidth: 1.4)
            ctx.restoreGState()
            return true
        }
        image.isTemplate = template
        if Thread.isMainThread { cache[key] = image }
        return image
    }

    /// Crisp 18x18 template icon for the macOS menu bar (`NSStatusItem`) reflecting timer/stopwatch live state.
    static func menuBarIcon(for kind: MenuBarIconKind) -> NSImage {
        let cacheKey: String
        switch kind {
        case .idle: cacheKey = "idle"
        case .stopwatchActive: cacheKey = "sw-active"
        case .stopwatchBreak: cacheKey = "sw-break"
        case .focusRing(let p): cacheKey = "focus-\(Int((p * 36).rounded()))"
        case .breakRing(let p): cacheKey = "break-\(Int((p * 36).rounded()))"
        case .pausedRing(let p): cacheKey = "paused-\(Int((p * 36).rounded()))"
        }
        if Thread.isMainThread, let cached = ringCache[cacheKey] { return cached }

        let size: CGFloat = 18
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { bounds in
            let center = NSPoint(x: bounds.midX, y: bounds.midY)
            let radius: CGFloat = 6.8

            switch kind {
            case .idle:
                // Clean minimalist tomato / timer ring with small top stem
                let ring = NSBezierPath()
                ring.appendArc(withCenter: NSPoint(x: center.x, y: center.y - 0.8), radius: 5.8, startAngle: 0, endAngle: 360)
                ring.lineWidth = 1.6
                NSColor.black.setStroke()
                ring.stroke()

                let stem = NSBezierPath()
                stem.move(to: NSPoint(x: center.x, y: center.y + 5.2))
                stem.curve(to: NSPoint(x: center.x + 2.6, y: center.y + 7.2),
                           controlPoint1: NSPoint(x: center.x + 0.5, y: center.y + 6.8),
                           controlPoint2: NSPoint(x: center.x + 1.6, y: center.y + 7.2))
                stem.lineWidth = 1.5
                stem.lineCapStyle = .round
                stem.stroke()

                let hand = NSBezierPath()
                hand.move(to: NSPoint(x: center.x, y: center.y + 2.2))
                hand.line(to: NSPoint(x: center.x, y: center.y - 0.8))
                hand.line(to: NSPoint(x: center.x + 2.4, y: center.y - 1.6))
                hand.lineWidth = 1.4
                hand.lineCapStyle = .round
                hand.lineJoinStyle = .round
                hand.stroke()

            case .focusRing(let progress), .breakRing(let progress), .pausedRing(let progress):
                // Track
                let track = NSBezierPath()
                track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
                track.lineWidth = 1.8
                NSColor.black.withAlphaComponent(0.28).setStroke()
                track.stroke()

                // Remaining / elapsed arc
                let step = max(0, min(36, Int((progress * 36).rounded())))
                let remainingSweep = 360.0 * (1.0 - CGFloat(step) / 36.0)
                if remainingSweep > 2 {
                    let arc = NSBezierPath()
                    arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - remainingSweep, clockwise: true)
                    arc.lineWidth = 2.0
                    arc.lineCapStyle = .round
                    NSColor.black.setStroke()
                    arc.stroke()
                }

                // Center glyph: pause bars when paused, cup/dot for break, solid dot for focus
                NSColor.black.setFill()
                if case .pausedRing = kind {
                    NSBezierPath(roundedRect: NSRect(x: center.x - 2.6, y: center.y - 2.6, width: 1.8, height: 5.2), xRadius: 0.6, yRadius: 0.6).fill()
                    NSBezierPath(roundedRect: NSRect(x: center.x + 0.8, y: center.y - 2.6, width: 1.8, height: 5.2), xRadius: 0.6, yRadius: 0.6).fill()
                } else if case .breakRing = kind {
                    let inner = NSBezierPath(ovalIn: NSRect(x: center.x - 2.2, y: center.y - 2.2, width: 4.4, height: 4.4))
                    inner.lineWidth = 1.3
                    NSColor.black.setStroke()
                    inner.stroke()
                } else {
                    NSBezierPath(ovalIn: NSRect(x: center.x - 2.1, y: center.y - 2.1, width: 4.2, height: 4.2)).fill()
                }

            case .stopwatchActive, .stopwatchBreak:
                let dial = NSBezierPath()
                dial.appendArc(withCenter: NSPoint(x: center.x, y: center.y - 0.8), radius: 5.8, startAngle: 0, endAngle: 360)
                dial.lineWidth = 1.7
                NSColor.black.setStroke()
                dial.stroke()

                // Top crown
                let crown = NSBezierPath()
                crown.move(to: NSPoint(x: center.x - 2.0, y: center.y + 6.8))
                crown.line(to: NSPoint(x: center.x + 2.0, y: center.y + 6.8))
                crown.lineWidth = 1.6
                crown.lineCapStyle = .round
                crown.stroke()

                if case .stopwatchBreak = kind {
                    NSColor.black.setFill()
                    NSBezierPath(roundedRect: NSRect(x: center.x - 2.2, y: center.y - 3.0, width: 1.5, height: 4.4), xRadius: 0.5, yRadius: 0.5).fill()
                    NSBezierPath(roundedRect: NSRect(x: center.x + 0.7, y: center.y - 3.0, width: 1.5, height: 4.4), xRadius: 0.5, yRadius: 0.5).fill()
                } else {
                    let needle = NSBezierPath()
                    needle.move(to: NSPoint(x: center.x, y: center.y - 0.8))
                    needle.line(to: NSPoint(x: center.x + 2.6, y: center.y + 2.0))
                    needle.lineWidth = 1.6
                    needle.lineCapStyle = .round
                    needle.stroke()
                }
            }
            return true
        }
        image.isTemplate = true
        if Thread.isMainThread { ringCache[cacheKey] = image }
        return image
    }

    private static func drawIcon(_ name: Name, lineWidth: CGFloat) {
        let p = NSBezierPath()
        p.lineWidth = lineWidth
        p.lineCapStyle = .round
        p.lineJoinStyle = .round

        switch name {
        case .tomato, .timer:
            p.appendArc(withCenter: NSPoint(x: 8, y: 7.4), radius: 5.4, startAngle: 0, endAngle: 360)
            p.move(to: NSPoint(x: 8, y: 10.4))
            p.line(to: NSPoint(x: 8, y: 7.4))
            p.line(to: NSPoint(x: 10.4, y: 6.4))
            p.move(to: NSPoint(x: 6.2, y: 14.2))
            p.line(to: NSPoint(x: 9.8, y: 14.2))
            p.stroke()
        case .stopwatch:
            p.appendArc(withCenter: NSPoint(x: 8, y: 7.2), radius: 5.2, startAngle: 0, endAngle: 360)
            p.move(to: NSPoint(x: 6.2, y: 14.0))
            p.line(to: NSPoint(x: 9.8, y: 14.0))
            p.move(to: NSPoint(x: 8, y: 12.4))
            p.line(to: NSPoint(x: 8, y: 14.0))
            p.move(to: NSPoint(x: 8, y: 7.2))
            p.line(to: NSPoint(x: 10.5, y: 9.7))
            p.stroke()
        case .tasks:
            p.move(to: NSPoint(x: 2.5, y: 11.8))
            p.line(to: NSPoint(x: 4.0, y: 10.3))
            p.line(to: NSPoint(x: 6.2, y: 13.0))
            p.move(to: NSPoint(x: 8.2, y: 11.6))
            p.line(to: NSPoint(x: 13.8, y: 11.6))
            p.move(to: NSPoint(x: 2.8, y: 7.8))
            p.line(to: NSPoint(x: 5.6, y: 7.8))
            p.move(to: NSPoint(x: 8.2, y: 7.8))
            p.line(to: NSPoint(x: 13.8, y: 7.8))
            p.move(to: NSPoint(x: 2.8, y: 4.0))
            p.line(to: NSPoint(x: 5.6, y: 4.0))
            p.move(to: NSPoint(x: 8.2, y: 4.0))
            p.line(to: NSPoint(x: 13.8, y: 4.0))
            p.stroke()
        case .calendar:
            let rect = NSBezierPath(roundedRect: NSRect(x: 2.2, y: 2.2, width: 11.6, height: 10.6), xRadius: 2.0, yRadius: 2.0)
            rect.lineWidth = lineWidth
            rect.stroke()
            p.move(to: NSPoint(x: 2.2, y: 9.6))
            p.line(to: NSPoint(x: 13.8, y: 9.6))
            p.move(to: NSPoint(x: 5.2, y: 12.8))
            p.line(to: NSPoint(x: 5.2, y: 14.3))
            p.move(to: NSPoint(x: 10.8, y: 12.8))
            p.line(to: NSPoint(x: 10.8, y: 14.3))
            p.stroke()
        case .stats:
            p.move(to: NSPoint(x: 3.5, y: 3.0))
            p.line(to: NSPoint(x: 3.5, y: 8.5))
            p.move(to: NSPoint(x: 8.0, y: 3.0))
            p.line(to: NSPoint(x: 8.0, y: 13.0))
            p.move(to: NSPoint(x: 12.5, y: 3.0))
            p.line(to: NSPoint(x: 12.5, y: 10.5))
            p.lineWidth = 2.2
            p.stroke()
        case .settings:
            p.appendArc(withCenter: NSPoint(x: 8, y: 8), radius: 2.4, startAngle: 0, endAngle: 360)
            p.stroke()
            let outer = NSBezierPath()
            outer.appendArc(withCenter: NSPoint(x: 8, y: 8), radius: 5.2, startAngle: 0, endAngle: 360)
            outer.lineWidth = 1.4
            let dash: [CGFloat] = [2.2, 2.0]
            outer.setLineDash(dash, count: 2, phase: 0)
            outer.stroke()
        case .play:
            p.move(to: NSPoint(x: 4.5, y: 3.0))
            p.line(to: NSPoint(x: 12.8, y: 8.0))
            p.line(to: NSPoint(x: 4.5, y: 13.0))
            p.close()
            p.fill()
        case .pause:
            NSBezierPath(roundedRect: NSRect(x: 4.2, y: 3.2, width: 2.5, height: 9.6), xRadius: 0.8, yRadius: 0.8).fill()
            NSBezierPath(roundedRect: NSRect(x: 9.3, y: 3.2, width: 2.5, height: 9.6), xRadius: 0.8, yRadius: 0.8).fill()
        case .stop:
            NSBezierPath(roundedRect: NSRect(x: 3.6, y: 3.6, width: 8.8, height: 8.8), xRadius: 1.8, yRadius: 1.8).fill()
        case .reset:
            p.appendArc(withCenter: NSPoint(x: 8, y: 8), radius: 4.8, startAngle: 35, endAngle: 310, clockwise: false)
            p.move(to: NSPoint(x: 11.4, y: 12.6))
            p.line(to: NSPoint(x: 12.6, y: 10.0))
            p.line(to: NSPoint(x: 9.6, y: 10.4))
            p.stroke()
        case .plus:
            p.move(to: NSPoint(x: 8, y: 3.2))
            p.line(to: NSPoint(x: 8, y: 12.8))
            p.move(to: NSPoint(x: 3.2, y: 8))
            p.line(to: NSPoint(x: 12.8, y: 8))
            p.stroke()
        case .minus:
            p.move(to: NSPoint(x: 3.2, y: 8))
            p.line(to: NSPoint(x: 12.8, y: 8))
            p.stroke()
        case .skip:
            p.move(to: NSPoint(x: 3.4, y: 3.6))
            p.line(to: NSPoint(x: 9.4, y: 8.0))
            p.line(to: NSPoint(x: 3.4, y: 12.4))
            p.close()
            p.fill()
            let bar = NSBezierPath()
            bar.move(to: NSPoint(x: 11.8, y: 3.6))
            bar.line(to: NSPoint(x: 11.8, y: 12.4))
            bar.lineWidth = 1.8
            bar.lineCapStyle = .round
            bar.stroke()
        case .check:
            p.move(to: NSPoint(x: 3.2, y: 8.2))
            p.line(to: NSPoint(x: 6.5, y: 4.6))
            p.line(to: NSPoint(x: 12.8, y: 11.6))
            p.lineWidth = 1.8
            p.stroke()
        case .circle:
            p.appendArc(withCenter: NSPoint(x: 8, y: 8), radius: 5.4, startAngle: 0, endAngle: 360)
            p.stroke()
        case .sync:
            p.appendArc(withCenter: NSPoint(x: 8, y: 8), radius: 4.8, startAngle: 30, endAngle: 170)
            p.move(to: NSPoint(x: 12.2, y: 10.6))
            p.line(to: NSPoint(x: 12.6, y: 8.2))
            p.line(to: NSPoint(x: 10.2, y: 8.6))
            p.stroke()
            let p2 = NSBezierPath()
            p2.lineWidth = lineWidth
            p2.lineCapStyle = .round
            p2.appendArc(withCenter: NSPoint(x: 8, y: 8), radius: 4.8, startAngle: 210, endAngle: 350)
            p2.move(to: NSPoint(x: 3.8, y: 5.4))
            p2.line(to: NSPoint(x: 3.4, y: 7.8))
            p2.line(to: NSPoint(x: 5.8, y: 7.4))
            p2.stroke()
        case .tag:
            p.move(to: NSPoint(x: 3.0, y: 8.2))
            p.line(to: NSPoint(x: 8.2, y: 13.4))
            p.line(to: NSPoint(x: 13.4, y: 13.4))
            p.line(to: NSPoint(x: 13.4, y: 8.2))
            p.line(to: NSPoint(x: 8.2, y: 3.0))
            p.close()
            p.stroke()
            NSBezierPath(ovalIn: NSRect(x: 9.8, y: 9.8, width: 1.8, height: 1.8)).fill()
        case .trash:
            p.move(to: NSPoint(x: 3.0, y: 12.0))
            p.line(to: NSPoint(x: 13.0, y: 12.0))
            p.move(to: NSPoint(x: 6.0, y: 12.0))
            p.line(to: NSPoint(x: 6.0, y: 13.6))
            p.line(to: NSPoint(x: 10.0, y: 13.6))
            p.line(to: NSPoint(x: 10.0, y: 12.0))
            p.move(to: NSPoint(x: 4.4, y: 12.0))
            p.line(to: NSPoint(x: 5.0, y: 3.0))
            p.line(to: NSPoint(x: 11.0, y: 3.0))
            p.line(to: NSPoint(x: 11.6, y: 12.0))
            p.stroke()
        case .edit:
            p.move(to: NSPoint(x: 3.0, y: 3.0))
            p.line(to: NSPoint(x: 6.2, y: 3.8))
            p.line(to: NSPoint(x: 13.0, y: 10.6))
            p.line(to: NSPoint(x: 10.4, y: 13.2))
            p.line(to: NSPoint(x: 3.6, y: 6.4))
            p.close()
            p.stroke()
        case .chevronLeft:
            p.move(to: NSPoint(x: 10.2, y: 3.4))
            p.line(to: NSPoint(x: 5.6, y: 8.0))
            p.line(to: NSPoint(x: 10.2, y: 12.6))
            p.stroke()
        case .chevronRight:
            p.move(to: NSPoint(x: 5.8, y: 3.4))
            p.line(to: NSPoint(x: 10.4, y: 8.0))
            p.line(to: NSPoint(x: 5.8, y: 12.6))
            p.stroke()
        case .chevronDown:
            p.move(to: NSPoint(x: 3.4, y: 10.2))
            p.line(to: NSPoint(x: 8.0, y: 5.6))
            p.line(to: NSPoint(x: 12.6, y: 10.2))
            p.stroke()
        case .chevronUp:
            p.move(to: NSPoint(x: 3.4, y: 5.8))
            p.line(to: NSPoint(x: 8.0, y: 10.4))
            p.line(to: NSPoint(x: 12.6, y: 5.8))
            p.stroke()
        case .openWindow:
            let rect = NSBezierPath(roundedRect: NSRect(x: 2.2, y: 2.8, width: 11.6, height: 10.4), xRadius: 2.0, yRadius: 2.0)
            rect.lineWidth = lineWidth
            rect.stroke()
            p.move(to: NSPoint(x: 2.2, y: 10.4))
            p.line(to: NSPoint(x: 13.8, y: 10.4))
            p.stroke()
        case .bell:
            p.move(to: NSPoint(x: 3.2, y: 4.8))
            p.line(to: NSPoint(x: 12.8, y: 4.8))
            p.move(to: NSPoint(x: 4.5, y: 4.8))
            p.line(to: NSPoint(x: 4.5, y: 8.8))
            p.appendArc(withCenter: NSPoint(x: 8, y: 8.8), radius: 3.5, startAngle: 180, endAngle: 0, clockwise: true)
            p.line(to: NSPoint(x: 11.5, y: 4.8))
            p.move(to: NSPoint(x: 6.8, y: 3.0))
            p.line(to: NSPoint(x: 9.2, y: 3.0))
            p.stroke()
        case .menuBar:
            let rect = NSBezierPath(roundedRect: NSRect(x: 2.0, y: 2.6, width: 12.0, height: 10.8), xRadius: 2.0, yRadius: 2.0)
            rect.lineWidth = lineWidth
            rect.stroke()
            NSBezierPath(rect: NSRect(x: 2.0, y: 10.2, width: 12.0, height: 3.2)).fill()
        case .demo:
            p.move(to: NSPoint(x: 8.0, y: 2.6))
            p.line(to: NSPoint(x: 9.6, y: 6.4))
            p.line(to: NSPoint(x: 13.4, y: 8.0))
            p.line(to: NSPoint(x: 9.6, y: 9.6))
            p.line(to: NSPoint(x: 8.0, y: 13.4))
            p.line(to: NSPoint(x: 6.4, y: 9.6))
            p.line(to: NSPoint(x: 2.6, y: 8.0))
            p.line(to: NSPoint(x: 6.4, y: 6.4))
            p.close()
            p.stroke()
        case .copy:
            let back = NSBezierPath(roundedRect: NSRect(x: 5.2, y: 5.2, width: 8.2, height: 8.2), xRadius: 1.5, yRadius: 1.5)
            back.lineWidth = lineWidth
            back.stroke()
            let front = NSBezierPath(roundedRect: NSRect(x: 2.6, y: 2.6, width: 8.2, height: 8.2), xRadius: 1.5, yRadius: 1.5)
            front.lineWidth = lineWidth
            front.stroke()
        case .restore:
            p.appendArc(withCenter: NSPoint(x: 8, y: 8), radius: 4.8, startAngle: 145, endAngle: 230, clockwise: true)
            p.move(to: NSPoint(x: 4.6, y: 12.6))
            p.line(to: NSPoint(x: 3.4, y: 10.0))
            p.line(to: NSPoint(x: 6.4, y: 10.4))
            p.stroke()
        }
    }
}
