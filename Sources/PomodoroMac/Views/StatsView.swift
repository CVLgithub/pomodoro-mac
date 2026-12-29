import AppKit
import PomodoroCore

/// Interactive CoreGraphics bar chart for Statistics (`Woche`, `Monat`, `Gesamt`).
final class StatsBarChartView: NSView {
    var bars: [StatsBar] = [] { didSet { needsDisplay = true } }
    var selectedKey: String? = nil { didSet { needsDisplay = true } }
    var palette: PomodoroPalette = .palette(for: .nebel) { didSet { needsDisplay = true } }
    var onSelectBar: ((StatsBar) -> Void)?

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard !bars.isEmpty else { return }
        let maxMin = max(30, bars.map { $0.minutes }.max() ?? 30)
        let padTop: CGFloat = 18
        let padBottom: CGFloat = 24
        let padX: CGFloat = 10
        let plotHeight = max(20, bounds.height - padTop - padBottom)
        let plotWidth = max(20, bounds.width - padX * 2)
        let count = CGFloat(bars.count)
        let gap: CGFloat = bars.count > 14 ? 3 : 10
        let barW = max(4, (plotWidth - gap * (count - 1)) / count)

        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: PomodoroTypography.micro,
            .foregroundColor: palette.muted
        ]

        // Baseline
        palette.hairline.setFill()
        NSRect(x: padX, y: padTop + plotHeight, width: plotWidth, height: 1).fill()

        for (i, bar) in bars.enumerated() {
            let x = padX + CGFloat(i) * (barW + gap)
            let frac = CGFloat(bar.minutes) / CGFloat(maxMin)
            let h = bar.minutes > 0 ? max(4, frac * plotHeight) : 2
            let y = padTop + plotHeight - h
            let rect = NSRect(x: x, y: y, width: barW, height: h)

            let color: NSColor
            if bar.key == selectedKey {
                color = palette.primaryBg
            } else if bar.isCurrent {
                color = palette.accent
            } else if bar.minutes > 0 {
                color = palette.accent.withAlphaComponent(0.55)
            } else {
                color = palette.track
            }
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: min(5, barW / 2), yRadius: min(5, barW / 2)).fill()

            if !bar.label.isEmpty {
                let s = NSAttributedString(string: bar.label, attributes: labelAttrs)
                let sz = s.size()
                s.draw(at: NSPoint(x: x + (barW - sz.width) / 2, y: padTop + plotHeight + 6))
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !bars.isEmpty else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let padX: CGFloat = 10
        let plotWidth = max(20, bounds.width - padX * 2)
        let step = plotWidth / CGFloat(bars.count)
        let idx = Int((pt.x - padX) / step)
        if idx >= 0 && idx < bars.count {
            let bar = bars[idx]
            selectedKey = (selectedKey == bar.key) ? nil : bar.key
            onSelectBar?(bar)
        }
    }
}

/// Statistics & Session history screen with period comparison, interactive bar chart, tag breakdown, and manual/edit sheets.
final class StatsView: NSView {
    private let state: AppState
    private var period: StatsPeriod = .week
    private var anchor: Date = Date()
    private var selectedBarKey: String? = nil

    private let headerRow = NSStackView()
    private let titleLabel = NSTextField(labelWithString: "Statistik")
    private let addSessionBtn = PillButton(title: "Session nachtragen", icon: VectorIcons.icon(.plus, size: 13), style: .primary)

    private let periodSegmented = NSSegmentedControl(labels: ["Tag", "Woche", "Monat", "Gesamt"], trackingMode: .selectOne, target: nil, action: nil)
    private let prevBtn = PillButton(icon: VectorIcons.icon(.chevronLeft, size: 13), style: .secondary)
    private let rangeLabel = NSTextField(labelWithString: "")
    private let nextBtn = PillButton(icon: VectorIcons.icon(.chevronRight, size: 13), style: .secondary)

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
        addSessionBtn.onClick = { [weak self] in self?.presentManualSessionSheet() }

        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        headerRow.addArrangedSubview(titleLabel)
        headerRow.addArrangedSubview(NSView())
        headerRow.addArrangedSubview(addSessionBtn)
        addSubview(headerRow)

        periodSegmented.selectedSegment = 1
        periodSegmented.target = self
        periodSegmented.action = #selector(periodChanged)

        prevBtn.onClick = { [weak self] in self?.shift(-1) }
        nextBtn.onClick = { [weak self] in self?.shift(1) }
        rangeLabel.font = PomodoroTypography.cardTitle

        let navRow = NSStackView(views: [periodSegmented, NSView(), prevBtn, rangeLabel, nextBtn])
        navRow.orientation = .horizontal
        navRow.alignment = .centerY
        navRow.spacing = 10
        navRow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(navRow)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        addSubview(scrollView)

        let docView = FlippedClipContentView()
        docView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = docView

        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 16
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            headerRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            headerRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            headerRow.topAnchor.constraint(equalTo: topAnchor, constant: 20),

            navRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            navRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            navRow.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: 14),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: navRow.bottomAnchor, constant: 12),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            docView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            contentStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor, constant: 24),
            contentStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor, constant: -24),
            contentStack.topAnchor.constraint(equalTo: docView.topAnchor, constant: 4),
            contentStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -28)
        ])
    }

    func refresh() {
        let p = state.palette
        let todayKey = PomodoroDate.todayDateKey()
        titleLabel.textColor = p.fg
        rangeLabel.textColor = p.fg
        for b in [addSessionBtn, prevBtn, nextBtn] { b.palette = p }

        rangeLabel.stringValue = StatsCalculator.formatRangeLabel(period: period, anchor: anchor, todayKey: todayKey)
        prevBtn.isHidden = (period == .all)
        nextBtn.isHidden = (period == .all)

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

        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        // 1. KPI cards row
        let deltaText = comparison.flatMap(StatsCalculator.formatPeriodComparison) ?? "\(filtered.count) Sessions"
        let kpi1 = makeKPICard(title: "Fokuszeit", value: PomodoroDate.formatHoursClock(summary.totalMinutes), subtitle: deltaText)
        let kpi2 = makeKPICard(title: "Ø pro aktivem Tag", value: PomodoroDate.formatMinutesLong(summary.averageMinutesPerActiveDay), subtitle: "\(summary.activeDays) aktive Tage")
        let kpi3 = makeKPICard(title: "Fokus-Serie", value: "\(streak) \(streak == 1 ? "Tag" : "Tage")", subtitle: streak > 0 ? "Weiter dranbleiben" : "Starte heute eine Runde")

        let kpiRow = NSStackView(views: [kpi1, kpi2, kpi3])
        kpiRow.orientation = .horizontal
        kpiRow.distribution = .fillEqually
        kpiRow.spacing = 12
        kpiRow.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(kpiRow)
        kpiRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        // 2. Bar Chart (for week / month / all)
        let bars = StatsCalculator.buildBars(period: period, anchor: anchor, sessions: state.sessions, todayKey: todayKey)
        if !bars.isEmpty {
            let chartCard = GlassCardView(cornerRadius: 16)
            chartCard.palette = p
            chartCard.isGlassEnabled = state.settings.glassEffectsEnabled
            chartCard.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(chartCard)
            chartCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let chartTitle = NSTextField(labelWithString: selectedBarInfo(bars: bars) ?? "Verlauf (Balken anklicken für Details)")
            chartTitle.font = PomodoroTypography.cardTitle
            chartTitle.textColor = p.sub

            let chartView = StatsBarChartView()
            chartView.bars = bars
            chartView.selectedKey = selectedBarKey
            chartView.palette = p
            chartView.translatesAutoresizingMaskIntoConstraints = false
            chartView.onSelectBar = { [weak self] bar in
                self?.selectedBarKey = (self?.selectedBarKey == bar.key) ? nil : bar.key
                self?.refresh()
            }

            let cStack = NSStackView(views: [chartTitle, chartView])
            cStack.orientation = .vertical
            cStack.alignment = .leading
            cStack.spacing = 8
            cStack.translatesAutoresizingMaskIntoConstraints = false
            chartCard.addSubview(cStack)

            NSLayoutConstraint.activate([
                cStack.leadingAnchor.constraint(equalTo: chartCard.leadingAnchor, constant: 16),
                cStack.trailingAnchor.constraint(equalTo: chartCard.trailingAnchor, constant: -16),
                cStack.topAnchor.constraint(equalTo: chartCard.topAnchor, constant: 14),
                cStack.bottomAnchor.constraint(equalTo: chartCard.bottomAnchor, constant: -12),
                chartView.widthAnchor.constraint(equalTo: cStack.widthAnchor),
                chartView.heightAnchor.constraint(equalToConstant: 160)
            ])
        }

        // 3. Tag Distribution
        if !summary.tags.isEmpty {
            let tagHeading = NSTextField(labelWithString: "Verteilung nach Tags")
            tagHeading.font = PomodoroTypography.sectionTitle
            tagHeading.textColor = p.sub
            contentStack.addArrangedSubview(tagHeading)

            let tagCard = GlassCardView(cornerRadius: 14)
            tagCard.palette = p
            tagCard.isGlassEnabled = state.settings.glassEffectsEnabled
            tagCard.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(tagCard)
            tagCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let tStack = NSStackView()
            tStack.orientation = .vertical
            tStack.alignment = .leading
            tStack.spacing = 10
            tStack.translatesAutoresizingMaskIntoConstraints = false
            tagCard.addSubview(tStack)
            NSLayoutConstraint.activate([
                tStack.leadingAnchor.constraint(equalTo: tagCard.leadingAnchor, constant: 16),
                tStack.trailingAnchor.constraint(equalTo: tagCard.trailingAnchor, constant: -16),
                tStack.topAnchor.constraint(equalTo: tagCard.topAnchor, constant: 14),
                tStack.bottomAnchor.constraint(equalTo: tagCard.bottomAnchor, constant: -14)
            ])

            let total = max(1, summary.totalMinutes)
            for entry in summary.tags {
                let tag = state.tag(by: entry.tagId)
                let color = tag.flatMap { NSColor.fromHex($0.color) } ?? p.accent
                let pct = Int((Double(entry.minutes) / Double(total) * 100.0).rounded())

                let dot = ColorDotView(diameter: 10, color: color)
                let nameLbl = NSTextField(labelWithString: tag?.name ?? "Allgemein")
                nameLbl.font = PomodoroTypography.bodyMedium
                nameLbl.textColor = p.fg
                let valLbl = NSTextField(labelWithString: "\(PomodoroDate.formatMinutesLong(entry.minutes)) (\(pct) %)")
                valLbl.font = PomodoroTypography.meta
                valLbl.textColor = p.muted

                let top = NSStackView(views: [dot, nameLbl, NSView(), valLbl])
                top.orientation = .horizontal
                top.alignment = .centerY
                top.spacing = 8

                let track = NSView()
                track.wantsLayer = true
                track.layer?.cornerRadius = 3
                track.layer?.backgroundColor = p.track.cgColor
                track.translatesAutoresizingMaskIntoConstraints = false
                let fill = NSView()
                fill.wantsLayer = true
                fill.layer?.cornerRadius = 3
                fill.layer?.backgroundColor = color.cgColor
                fill.translatesAutoresizingMaskIntoConstraints = false
                track.addSubview(fill)

                let rowStack = NSStackView(views: [top, track])
                rowStack.orientation = .vertical
                rowStack.alignment = .leading
                rowStack.spacing = 5
                tStack.addArrangedSubview(rowStack)

                NSLayoutConstraint.activate([
                    rowStack.widthAnchor.constraint(equalTo: tStack.widthAnchor),
                    top.widthAnchor.constraint(equalTo: rowStack.widthAnchor),
                    track.widthAnchor.constraint(equalTo: rowStack.widthAnchor),
                    track.heightAnchor.constraint(equalToConstant: 6),
                    fill.leadingAnchor.constraint(equalTo: track.leadingAnchor),
                    fill.topAnchor.constraint(equalTo: track.topAnchor),
                    fill.bottomAnchor.constraint(equalTo: track.bottomAnchor),
                    fill.widthAnchor.constraint(equalTo: track.widthAnchor, multiplier: CGFloat(max(0.02, Double(entry.minutes) / Double(total))))
                ])
            }
        }

        // 4. Session list
        let sessionsHeading = NSTextField(labelWithString: "Sessions (\(filtered.count))")
        sessionsHeading.font = PomodoroTypography.sectionTitle
        sessionsHeading.textColor = p.sub
        contentStack.addArrangedSubview(sessionsHeading)

        if filtered.isEmpty {
            let empty = NSTextField(labelWithString: "Keine Sessions in diesem Zeitraum.")
            empty.font = PomodoroTypography.body
            empty.textColor = p.muted
            contentStack.addArrangedSubview(empty)
        } else {
            let sessCard = GlassCardView(cornerRadius: 14)
            sessCard.palette = p
            sessCard.isGlassEnabled = state.settings.glassEffectsEnabled
            sessCard.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(sessCard)
            sessCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let sStack = NSStackView()
            sStack.orientation = .vertical
            sStack.alignment = .leading
            sStack.spacing = 0
            sStack.translatesAutoresizingMaskIntoConstraints = false
            sessCard.addSubview(sStack)
            NSLayoutConstraint.activate([
                sStack.leadingAnchor.constraint(equalTo: sessCard.leadingAnchor, constant: 14),
                sStack.trailingAnchor.constraint(equalTo: sessCard.trailingAnchor, constant: -14),
                sStack.topAnchor.constraint(equalTo: sessCard.topAnchor, constant: 6),
                sStack.bottomAnchor.constraint(equalTo: sessCard.bottomAnchor, constant: -6)
            ])

            for (idx, session) in filtered.prefix(40).enumerated() {
                let tag = state.tag(by: session.tagId)
                let dot = ColorDotView(diameter: 8, color: tag.flatMap { NSColor.fromHex($0.color) } ?? p.accent)
                let title = NSTextField(labelWithString: session.title)
                title.font = PomodoroTypography.bodyMedium
                title.textColor = p.fg
                title.lineBreakMode = .byTruncatingTail

                let timeRange = "\(PomodoroDate.formatShortDateLabel(session.date)) · \(PomodoroDate.formatTimeLabel(fromISO: session.startTime))–\(PomodoroDate.formatTimeLabel(fromISO: session.endTime)) · \(tag?.name ?? "Allgemein")"
                let meta = NSTextField(labelWithString: timeRange)
                meta.font = PomodoroTypography.meta
                meta.textColor = p.muted

                let left = NSStackView(views: [title, meta])
                left.orientation = .vertical
                left.alignment = .leading
                left.spacing = 2

                let durLbl = NSTextField(labelWithString: PomodoroDate.formatMinutesLong(session.durationMinutes))
                durLbl.font = PomodoroTypography.bodyMedium
                durLbl.textColor = p.fg

                let editBtn = PillButton(icon: VectorIcons.icon(.edit, size: 13), style: .subtle) { [weak self] in
                    self?.presentEditSessionSheet(session)
                }
                editBtn.palette = p

                let row = NSStackView(views: [dot, left, NSView(), durLbl, editBtn])
                row.orientation = .horizontal
                row.alignment = .centerY
                row.spacing = 10
                row.edgeInsets = NSEdgeInsets(top: 8, left: 2, bottom: 8, right: 2)
                sStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: sStack.widthAnchor).isActive = true

                if idx < min(filtered.count, 40) - 1 {
                    let sep = NSView()
                    sep.wantsLayer = true
                    sep.layer?.backgroundColor = p.hairline.cgColor
                    sep.translatesAutoresizingMaskIntoConstraints = false
                    sStack.addArrangedSubview(sep)
                    sep.widthAnchor.constraint(equalTo: sStack.widthAnchor).isActive = true
                    sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
                }
            }
        }
    }

    private func selectedBarInfo(bars: [StatsBar]) -> String? {
        guard let key = selectedBarKey, let bar = bars.first(where: { $0.key == key }) else { return nil }
        return "\(bar.key): \(PomodoroDate.formatMinutesLong(bar.minutes))"
    }

    private func makeKPICard(title: String, value: String, subtitle: String) -> NSView {
        let p = state.palette
        let card = GlassCardView(cornerRadius: 14)
        card.palette = p
        card.isGlassEnabled = state.settings.glassEffectsEnabled

        let tLbl = NSTextField(labelWithString: title)
        tLbl.font = PomodoroTypography.meta
        tLbl.textColor = p.muted

        let vLbl = NSTextField(labelWithString: value)
        vLbl.font = PomodoroTypography.kpiNumber
        vLbl.textColor = p.fg

        let sLbl = NSTextField(labelWithString: subtitle)
        sLbl.font = PomodoroTypography.meta
        sLbl.textColor = p.sub

        let stack = NSStackView(views: [tLbl, vLbl, sLbl])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        return card
    }

    @objc private func periodChanged() {
        let idx = periodSegmented.selectedSegment
        guard idx >= 0 && idx < StatsPeriod.allCases.count else { return }
        period = StatsPeriod.allCases[idx]
        selectedBarKey = nil
        refresh()
    }

    private func shift(_ dir: Int) {
        anchor = StatsCalculator.shiftAnchor(period: period, anchor: anchor, direction: dir)
        selectedBarKey = nil
        refresh()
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
