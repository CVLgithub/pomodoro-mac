import AppKit
import PomodoroCore

/// Exact 1:1 Web App bar chart (`app/(tabs)/stats.tsx`):
/// Monochrome `palette.fg` bars (`radius: 6`), hour/min value labels above each bar,
/// weekday/month labels below (current day bold), click bar to drill down into day/month.
final class StatsBarChartView: NSView {
    var bars: [StatsBar] = [] { didSet { needsDisplay = true } }
    var period: StatsPeriod = .week { didSet { needsDisplay = true } }
    var palette: PomodoroPalette = .palette(for: .nebel) { didSet { needsDisplay = true } }
    var onSelectBar: ((StatsBar) -> Void)?

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard !bars.isEmpty else { return }
        let maxMin = max(1, bars.map { $0.minutes }.max() ?? 1)
        let padTop: CGFloat = 20
        let padBottom: CGFloat = 22
        let padX: CGFloat = 8
        let plotHeight = max(24, bounds.height - padTop - padBottom)
        let plotWidth = max(20, bounds.width - padX * 2)
        let count = CGFloat(bars.count)
        let gap: CGFloat = bars.count > 14 ? 3 : 6
        let barW = max(4, (plotWidth - gap * (count - 1)) / count)

        let valAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: palette.sub
        ]

        for (i, bar) in bars.enumerated() {
            let x = padX + CGFloat(i) * (barW + gap)
            let h: CGFloat = bar.minutes > 0 ? max(4, CGFloat(bar.minutes) / CGFloat(maxMin) * plotHeight) : 4
            let y = padTop + plotHeight - h
            let rect = NSRect(x: x, y: y, width: barW, height: h)

            (bar.minutes > 0 ? palette.fg : palette.track).setFill()
            NSBezierPath(roundedRect: rect, xRadius: min(6, barW / 2), yRadius: min(6, barW / 2)).fill()

            // Value above bar (week & all)
            if period != .month && bar.minutes > 0 {
                let text = period == .all
                    ? (bar.minutes < 60 ? "\(bar.minutes)m" : "\(Int((Double(bar.minutes) / 60.0).rounded()))h")
                    : PomodoroDate.formatHoursClock(bar.minutes)
                let s = NSAttributedString(string: text, attributes: valAttrs)
                let sz = s.size()
                s.draw(at: NSPoint(x: x + (barW - sz.width) / 2, y: max(0, y - 16)))
            }

            if !bar.label.isEmpty {
                let lblAttrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: period == .all ? 11 : 12, weight: bar.isCurrent ? .bold : .medium),
                    .foregroundColor: bar.isCurrent ? palette.fg : palette.sub
                ]
                let s = NSAttributedString(string: bar.label, attributes: lblAttrs)
                let sz = s.size()
                s.draw(at: NSPoint(x: x + (barW - sz.width) / 2, y: padTop + plotHeight + 6))
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !bars.isEmpty else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let padX: CGFloat = 8
        let plotWidth = max(20, bounds.width - padX * 2)
        let step = plotWidth / CGFloat(bars.count)
        let idx = Int((pt.x - padX) / step)
        if idx >= 0 && idx < bars.count {
            onSelectBar?(bars[idx])
        }
    }
}

/// Exact 1:1 Web App Statistics screen (`app/(tabs)/stats.tsx`):
/// - Header: `Statistik` 28pt bold + `44×44` circular primary `+` button
/// - Glass `WebSegmentedControl` (`Tag` | `Woche` | `Monat` | `Gesamt`)
/// - Centered hero: `< range >`, HUGE `80pt` bold total (`3:55`), detail subtitle, pill badges (`+124 % ggü. Vorwoche`, `6 Tage in Folge`)
/// - Monochrome bar chart in `Glass(radius: 30)`, monochrome tag bars in `Glass(radius: 26)`, sessions list in `Glass(radius: 26)`
final class StatsView: NSView {
    private let state: AppState
    private var period: StatsPeriod = .week
    private var anchor: Date = Date()

    private let titleLabel = NSTextField(labelWithString: "Statistik")
    private let addCircleBtn = PillButton(icon: VectorIcons.icon(.plus, size: 18), style: .primary)
    private let segmented = WebSegmentedControl(labels: ["Tag", "Woche", "Monat", "Gesamt"])

    private let scrollView = NSScrollView()
    private let contentStack = NSStackView()

    init(state: AppState) {
        self.state = state
        super.init(frame: .zero)
        setupUI()
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        titleLabel.font = PomodoroTypography.pageTitle
        addCircleBtn.cornerRadius = 22
        addCircleBtn.toolTip = "Session nachtragen"
        addCircleBtn.onClick = { [weak self] in self?.presentManualSessionSheet() }

        let headerRow = NSStackView(views: [titleLabel, NSView(), addCircleBtn])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(headerRow)

        segmented.selectedIndex = 1
        segmented.onSelect = { [weak self] idx in
            guard idx >= 0 && idx < StatsPeriod.allCases.count else { return }
            self?.period = StatsPeriod.allCases[idx]
            self?.anchor = Date()
            self?.refresh()
        }
        addSubview(segmented)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        addSubview(scrollView)

        let docView = FlippedClipContentView()
        docView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = docView

        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            addCircleBtn.widthAnchor.constraint(equalToConstant: 44),
            addCircleBtn.heightAnchor.constraint(equalToConstant: 44),

            headerRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            headerRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            headerRow.topAnchor.constraint(equalTo: topAnchor, constant: 8),

            segmented.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            segmented.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: 12),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 8),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            docView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            contentStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor, constant: -16),
            contentStack.topAnchor.constraint(equalTo: docView.topAnchor, constant: 4),
            contentStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -20)
        ])
    }

    func refresh() {
        let p = state.palette
        let glass = state.settings.glassEffectsEnabled
        let todayKey = PomodoroDate.todayDateKey()

        titleLabel.textColor = p.fg
        addCircleBtn.palette = p
        segmented.palette = p
        segmented.isGlassEnabled = glass
        segmented.selectedIndex = StatsPeriod.allCases.firstIndex(of: period) ?? 1

        let range = StatsCalculator.range(for: period, anchor: anchor)
        let filtered = StatsCalculator.filterSessions(state.sessions, in: range)
        let summary = StatsCalculator.summarize(filtered)
        let streak = StatsCalculator.computeFocusStreak(sessions: state.sessions, todayKey: todayKey)
        let comparison = StatsCalculator.comparePreviousPeriod(
            period: period,
            anchor: anchor,
            sessions: state.sessions,
            currentMinutes: summary.totalMinutes,
            todayKey: todayKey
        )
        let canGoForward = (range != nil && range!.endKey < todayKey)

        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        // 1. Centered Hero Block (exact stats.tsx look!)
        let heroStack = NSStackView()
        heroStack.orientation = .vertical
        heroStack.alignment = .centerX
        heroStack.spacing = 4
        heroStack.translatesAutoresizingMaskIntoConstraints = false

        let rangeLbl = NSTextField(labelWithString: StatsCalculator.formatRangeLabel(period: period, anchor: anchor, todayKey: todayKey))
        rangeLbl.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        rangeLbl.textColor = p.fg

        var navViews: [NSView] = []
        if range != nil {
            let prev = PillButton(icon: VectorIcons.icon(.chevronLeft, size: 15), style: .subtle) { [weak self] in
                guard let self = self else { return }
                self.anchor = StatsCalculator.shiftAnchor(period: self.period, anchor: self.anchor, direction: -1)
                self.refresh()
            }
            prev.palette = p
            navViews.append(prev)
        }
        navViews.append(rangeLbl)
        if range != nil {
            let next = PillButton(icon: VectorIcons.icon(.chevronRight, size: 15), style: .subtle) { [weak self] in
                guard let self = self else { return }
                self.anchor = StatsCalculator.shiftAnchor(period: self.period, anchor: self.anchor, direction: 1)
                self.refresh()
            }
            next.palette = p
            next.isEnabled = canGoForward
            navViews.append(next)
        }
        let rangeRow = NSStackView(views: navViews)
        rangeRow.orientation = .horizontal
        rangeRow.alignment = .centerY
        rangeRow.spacing = 8
        heroStack.addArrangedSubview(rangeRow)

        let totalLbl = NSTextField(labelWithString: "")
        totalLbl.alignment = .center
        totalLbl.attributedStringValue = NSAttributedString(
            string: PomodoroDate.formatHoursClock(summary.totalMinutes),
            attributes: [
                .font: PomodoroTypography.statsHero,
                .foregroundColor: p.fg,
                .kern: -3.5
            ]
        )
        heroStack.addArrangedSubview(totalLbl)

        let detailText: String
        if period == .day {
            if let goalH = state.settings.notifications.dailyFocusGoalHours, goalH > 0 {
                let gm = Int((goalH * 60).rounded())
                let pct = Int((Double(summary.totalMinutes) / Double(max(1, gm)) * 100).rounded())
                detailText = "Stunden · Ziel \(PomodoroDate.formatHoursClock(gm)) · \(pct) %"
            } else {
                detailText = "Stunden"
            }
        } else if summary.activeDays == 0 {
            detailText = "Stunden"
        } else {
            let dayWord = summary.activeDays == 1 ? "1 aktiver Tag" : "\(summary.activeDays) aktive Tage"
            detailText = "Stunden · Ø \(PomodoroDate.formatHoursClock(summary.averageMinutesPerActiveDay)) je aktivem Tag · \(dayWord)"
        }
        let detailLbl = NSTextField(labelWithString: detailText)
        detailLbl.font = NSFont.systemFont(ofSize: 15, weight: .medium)
        detailLbl.textColor = p.sub
        heroStack.addArrangedSubview(detailLbl)

        // Pill badges (`+124 % ggü. Vorwoche` · `6 Tage in Folge`)
        var badges: [NSView] = []
        if let cmp = comparison, let cmpText = StatsCalculator.formatPeriodComparison(cmp) {
            badges.append(makeBadgePill(text: cmpText, dotColor: (cmp.changePercent ?? 0) > 0 ? p.success : p.sub))
        }
        if streak >= 2 {
            badges.append(makeBadgePill(text: "\(streak) Tage in Folge", dotColor: p.warning))
        }
        if !badges.isEmpty {
            let badgeRow = NSStackView(views: badges)
            badgeRow.orientation = .horizontal
            badgeRow.spacing = 8
            badgeRow.edgeInsets = NSEdgeInsets(top: 6, left: 0, bottom: 2, right: 0)
            heroStack.addArrangedSubview(badgeRow)
        }

        contentStack.addArrangedSubview(heroStack)
        heroStack.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        // 2. Bar chart (`Glass(radius: 30)`)
        let bars = StatsCalculator.buildBars(period: period, anchor: anchor, sessions: state.sessions, todayKey: todayKey)
        if !bars.isEmpty {
            let chartCard = GlassCardView(cornerRadius: 30)
            chartCard.palette = p
            chartCard.isGlassEnabled = glass
            chartCard.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(chartCard)
            chartCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let chart = StatsBarChartView()
            chart.bars = bars
            chart.period = period
            chart.palette = p
            chart.translatesAutoresizingMaskIntoConstraints = false
            chart.onSelectBar = { [weak self] bar in
                guard let self = self else { return }
                if self.period == .all {
                    let parts = bar.key.split(separator: "-").compactMap { Int($0) }
                    if parts.count == 2, let date = PomodoroDate.parseDateKey(String(format: "%04d-%02d-01", parts[0], parts[1])) {
                        self.period = .month
                        self.anchor = date
                        self.refresh()
                    }
                } else if bar.key <= todayKey, let date = PomodoroDate.parseDateKey(bar.key) {
                    self.period = .day
                    self.anchor = date
                    self.refresh()
                }
            }
            chartCard.addSubview(chart)
            NSLayoutConstraint.activate([
                chart.leadingAnchor.constraint(equalTo: chartCard.leadingAnchor, constant: 12),
                chart.trailingAnchor.constraint(equalTo: chartCard.trailingAnchor, constant: -12),
                chart.topAnchor.constraint(equalTo: chartCard.topAnchor, constant: 14),
                chart.bottomAnchor.constraint(equalTo: chartCard.bottomAnchor, constant: -10),
                chart.heightAnchor.constraint(equalToConstant: 132)
            ])
        }

        // 3. Tag distribution (`Glass(radius: 26)` with monochrome `fg` bars like stats.tsx!)
        if !summary.tags.isEmpty {
            let tagCard = GlassCardView(cornerRadius: 26)
            tagCard.palette = p
            tagCard.isGlassEnabled = glass
            tagCard.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(tagCard)
            tagCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let tStack = NSStackView()
            tStack.orientation = .vertical
            tStack.alignment = .leading
            tStack.spacing = 6
            tStack.translatesAutoresizingMaskIntoConstraints = false
            tagCard.addSubview(tStack)
            NSLayoutConstraint.activate([
                tStack.leadingAnchor.constraint(equalTo: tagCard.leadingAnchor, constant: 18),
                tStack.trailingAnchor.constraint(equalTo: tagCard.trailingAnchor, constant: -18),
                tStack.topAnchor.constraint(equalTo: tagCard.topAnchor, constant: 10),
                tStack.bottomAnchor.constraint(equalTo: tagCard.bottomAnchor, constant: -10)
            ])

            let maxTagMin = max(1, summary.tags.map { $0.minutes }.max() ?? 1)
            for entry in summary.tags {
                let tag = state.tag(by: entry.tagId)
                let dot = ColorDotView(diameter: 10, color: tag.flatMap { NSColor.fromHex($0.color) } ?? p.muted)
                let name = NSTextField(labelWithString: tag?.name ?? "Allgemein")
                name.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
                name.textColor = p.fg
                name.lineBreakMode = .byTruncatingTail
                name.widthAnchor.constraint(equalToConstant: 112).isActive = true

                let track = NSView()
                track.wantsLayer = true
                track.layer?.cornerRadius = 3
                track.layer?.backgroundColor = p.track.cgColor
                track.translatesAutoresizingMaskIntoConstraints = false
                let fill = NSView()
                fill.wantsLayer = true
                fill.layer?.cornerRadius = 3
                fill.layer?.backgroundColor = p.fg.cgColor
                fill.translatesAutoresizingMaskIntoConstraints = false
                track.addSubview(fill)

                let val = NSTextField(labelWithString: PomodoroDate.formatHoursClock(entry.minutes))
                val.font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .regular)
                val.textColor = p.sub
                val.alignment = .right
                val.widthAnchor.constraint(equalToConstant: 46).isActive = true

                let row = NSStackView(views: [dot, name, track, val])
                row.orientation = .horizontal
                row.alignment = .centerY
                row.spacing = 10
                tStack.addArrangedSubview(row)

                NSLayoutConstraint.activate([
                    row.widthAnchor.constraint(equalTo: tStack.widthAnchor),
                    row.heightAnchor.constraint(equalToConstant: 36),
                    track.heightAnchor.constraint(equalToConstant: 6),
                    fill.leadingAnchor.constraint(equalTo: track.leadingAnchor),
                    fill.topAnchor.constraint(equalTo: track.topAnchor),
                    fill.bottomAnchor.constraint(equalTo: track.bottomAnchor),
                    fill.widthAnchor.constraint(equalTo: track.widthAnchor, multiplier: CGFloat(max(0.03, Double(entry.minutes) / Double(maxTagMin))))
                ])
            }
        }

        // 4. Sessions list (`Glass(radius: 26)`)
        let sessHdr = NSTextField(labelWithString: filtered.count == 1 ? "1 Session" : "\(filtered.count) Sessions")
        sessHdr.font = PomodoroTypography.sectionTitle
        sessHdr.textColor = p.sub
        contentStack.addArrangedSubview(sessHdr)

        if !filtered.isEmpty {
            let sCard = GlassCardView(cornerRadius: 26)
            sCard.palette = p
            sCard.isGlassEnabled = glass
            sCard.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(sCard)
            sCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let sStack = NSStackView()
            sStack.orientation = .vertical
            sStack.alignment = .leading
            sStack.spacing = 0
            sStack.translatesAutoresizingMaskIntoConstraints = false
            sCard.addSubview(sStack)
            NSLayoutConstraint.activate([
                sStack.leadingAnchor.constraint(equalTo: sCard.leadingAnchor, constant: 18),
                sStack.trailingAnchor.constraint(equalTo: sCard.trailingAnchor, constant: -14),
                sStack.topAnchor.constraint(equalTo: sCard.topAnchor, constant: 4),
                sStack.bottomAnchor.constraint(equalTo: sCard.bottomAnchor, constant: -4)
            ])

            for (idx, session) in filtered.prefix(30).enumerated() {
                if idx > 0 {
                    let sep = NSView()
                    sep.wantsLayer = true
                    sep.layer?.backgroundColor = p.hairline.cgColor
                    sep.translatesAutoresizingMaskIntoConstraints = false
                    sStack.addArrangedSubview(sep)
                    sep.widthAnchor.constraint(equalTo: sStack.widthAnchor).isActive = true
                    sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
                }

                let tag = state.tag(by: session.tagId)
                let dot = ColorDotView(diameter: 10, color: tag.flatMap { NSColor.fromHex($0.color) } ?? p.muted)
                let sTitle = NSTextField(labelWithString: session.title)
                sTitle.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
                sTitle.textColor = p.fg
                sTitle.lineBreakMode = .byTruncatingTail

                let datePrefix = period == .day ? "" : "\(PomodoroDate.formatShortDateLabel(session.date)) · "
                let sMeta = NSTextField(labelWithString: "\(datePrefix)\(PomodoroDate.formatTimeLabel(fromISO: session.startTime))–\(PomodoroDate.formatTimeLabel(fromISO: session.endTime))")
                sMeta.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
                sMeta.textColor = p.sub

                let copy = NSStackView(views: [sTitle, sMeta])
                copy.orientation = .vertical
                copy.alignment = .leading
                copy.spacing = 1

                let dur = NSTextField(labelWithString: PomodoroDate.formatHoursClock(session.durationMinutes))
                dur.font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
                dur.textColor = p.fg

                let editBtn = PillButton(icon: VectorIcons.icon(.edit, size: 13), style: .subtle) { [weak self] in
                    self?.presentEditSessionSheet(session)
                }
                editBtn.palette = p

                let row = NSStackView(views: [dot, copy, NSView(), dur, editBtn])
                row.orientation = .horizontal
                row.alignment = .centerY
                row.spacing = 10
                row.edgeInsets = NSEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
                sStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: sStack.widthAnchor).isActive = true
            }
        }
    }

    private func makeBadgePill(text: String, dotColor: NSColor) -> NSView {
        let p = state.palette
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.cornerRadius = 15
        pill.layer?.backgroundColor = p.glassInner.cgColor
        pill.translatesAutoresizingMaskIntoConstraints = false

        let dot = ColorDotView(diameter: 7, color: dotColor)
        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        lbl.textColor = p.fg

        let row = NSStackView(views: [dot, lbl])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(row)
        NSLayoutConstraint.activate([
            pill.heightAnchor.constraint(equalToConstant: 30),
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -12),
            row.centerYAnchor.constraint(equalTo: pill.centerYAnchor)
        ])
        return pill
    }

    // MARK: - Manual & Edit Session Sheets

    private func presentManualSessionSheet() {
        let alert = NSAlert()
        alert.messageText = "Vergangene Session nachtragen"
        alert.addButton(withTitle: "Speichern")
        alert.addButton(withTitle: "Abbrechen")

        let now = Date()
        let end = now.addingTimeInterval(-60)
        let start = end.addingTimeInterval(-25 * 60)

        let titleField = NSTextField(string: PomodoroConstants.freeSessionTitle)
        let dateField = NSTextField(string: PomodoroDate.formatDateKey(start))
        let startField = NSTextField(string: PomodoroDate.formatTimeLabel(start))
        let endField = NSTextField(string: PomodoroDate.formatTimeLabel(end))
        let tagPop = NSPopUpButton(frame: .zero, pullsDown: false)
        let activeTags = state.activeTags
        for t in activeTags { tagPop.addItem(withTitle: t.name) }

        let form = NSStackView(views: [
            NSTextField(labelWithString: "Name:"), titleField,
            NSTextField(labelWithString: "Tag:"), tagPop,
            NSTextField(labelWithString: "Datum (JJJJ-MM-TT):"), dateField,
            NSTextField(labelWithString: "Startzeit (HH:MM):"), startField,
            NSTextField(labelWithString: "Endzeit (HH:MM):"), endField
        ])
        form.orientation = .vertical
        form.alignment = .leading
        form.spacing = 6
        form.frame = NSRect(x: 0, y: 0, width: 300, height: 240)
        for v in [titleField, dateField, startField, endField, tagPop] {
            v.widthAnchor.constraint(equalToConstant: 290).isActive = true
        }
        alert.accessoryView = form

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] resp in
            guard let self = self, resp == .alertFirstButtonReturn else { return }
            let draft = ManualSessionDraft(
                title: titleField.stringValue,
                date: dateField.stringValue,
                startTime: startField.stringValue,
                endTime: endField.stringValue
            )
            switch SessionInputValidator.validateManualSession(draft) {
            case .success(let range):
                let tagId = (tagPop.indexOfSelectedItem >= 0 && tagPop.indexOfSelectedItem < activeTags.count)
                    ? activeTags[tagPop.indexOfSelectedItem].id
                    : PomodoroConstants.generalTagID
                self.state.createManualSession(title: draft.title, date: draft.date, start: range.start, end: range.end, tagId: tagId)
            case .failure(let err):
                self.state.postToast(err.message, isError: true)
            }
        }
        if let win = window { alert.beginSheetModal(for: win, completionHandler: handle) }
        else { handle(alert.runModal()) }
    }

    private func presentEditSessionSheet(_ session: Session) {
        let alert = NSAlert()
        alert.messageText = "Session bearbeiten"
        alert.addButton(withTitle: "Sichern")
        alert.addButton(withTitle: "Abbrechen")
        alert.addButton(withTitle: "Löschen")

        let draft0 = SessionInputValidator.toEditDraft(session: session)
        let titleField = NSTextField(string: draft0.title)
        let dateField = NSTextField(string: draft0.date)
        let startField = NSTextField(string: draft0.startTime)
        let endField = NSTextField(string: draft0.endTime)
        let focusField = NSTextField(string: draft0.focusMinutes)
        let pauseField = NSTextField(string: draft0.pauseMinutes)

        let tagPop = NSPopUpButton(frame: .zero, pullsDown: false)
        let activeTags = state.activeTags
        for t in activeTags { tagPop.addItem(withTitle: t.name) }
        if let idx = activeTags.firstIndex(where: { $0.id == session.tagId }) { tagPop.selectItem(at: idx) }

        let form = NSStackView(views: [
            NSTextField(labelWithString: "Name:"), titleField,
            NSTextField(labelWithString: "Tag:"), tagPop,
            NSTextField(labelWithString: "Datum (JJJJ-MM-TT):"), dateField,
            NSTextField(labelWithString: "Start (HH:MM) / Ende (HH:MM):"),
            NSStackView(views: [startField, endField]),
            NSTextField(labelWithString: "Lernzeit (Min.) / Pause (Min.):"),
            NSStackView(views: [focusField, pauseField])
        ])
        form.orientation = .vertical
        form.alignment = .leading
        form.spacing = 6
        form.frame = NSRect(x: 0, y: 0, width: 320, height: 245)
        for v in [titleField, dateField, tagPop] { v.widthAnchor.constraint(equalToConstant: 310).isActive = true }
        for v in [startField, endField, focusField, pauseField] { v.widthAnchor.constraint(equalToConstant: 150).isActive = true }
        alert.accessoryView = form

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] resp in
            guard let self = self else { return }
            if resp == .alertThirdButtonReturn {
                self.state.softDeleteSession(session)
                return
            }
            guard resp == .alertFirstButtonReturn else { return }
            let draft = SessionEditDraft(
                title: titleField.stringValue,
                date: dateField.stringValue,
                startTime: startField.stringValue,
                endTime: endField.stringValue,
                focusMinutes: focusField.stringValue,
                pauseMinutes: pauseField.stringValue
            )
            switch SessionInputValidator.validateEdit(session: session, draft: draft) {
            case .success(let res):
                let tagId = (tagPop.indexOfSelectedItem >= 0 && tagPop.indexOfSelectedItem < activeTags.count)
                    ? activeTags[tagPop.indexOfSelectedItem].id
                    : session.tagId
                self.state.updateSession(session, result: res, tagId: tagId)
            case .failure(let err):
                self.state.postToast(err.message, isError: true)
            }
        }
        if let win = window { alert.beginSheetModal(for: win, completionHandler: handle) }
        else { handle(alert.runModal()) }
    }
}
