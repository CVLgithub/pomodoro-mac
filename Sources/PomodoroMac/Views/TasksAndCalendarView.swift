import AppKit
import PomodoroCore

/// Exact 1:1 Web App Tasks & Calendar screen (`app/(tabs)/tasks.tsx`):
/// - Header: `Aufgaben` 28pt bold + `44×44` circular primary `+` button
/// - Glass `WebSegmentedControl` (`Liste` | `Kalender`)
/// - Glass `TaskComposer` (`radius: 26`), horizontal tag filter pills (`radius: 20`)
/// - Grouped sections (`Überfällig · N` with `Alle auf heute`, `Heute · N`, `Demnächst · N`, `Wiederkehrend · N`, `Ohne Datum · N`)
/// - Collapsible `Erledigt` glass pill (`radius: 25`)
final class TasksAndCalendarView: NSView {
    private let state: AppState
    var onStartFocusTask: ((String) -> Void)?

    private var showCalendar = false
    private var showCompleted = false
    private var selectedTagFilterId: String? = nil
    private var calendarMonthAnchor: Date = PomodoroDate.monthStart()
    private var selectedCalendarDateKey: String = PomodoroDate.todayDateKey()

    private let titleLabel = NSTextField(labelWithString: "Aufgaben")
    private let addCircleButton = PillButton(icon: VectorIcons.icon(.plus, size: 18), style: .primary)
    private let segmented = WebSegmentedControl(labels: ["Liste", "Kalender"])

    private let scrollView = NSScrollView()
    private let contentStack = NSStackView()

    // Inline quick composer inside scroll content
    private let composerCard = GlassCardView(cornerRadius: 26)
    private let quickTitleField = NSTextField()
    private let quickAddSendBtn = PillButton(icon: VectorIcons.icon(.plus, size: 15), style: .primary)

    init(state: AppState) {
        self.state = state
        super.init(frame: .zero)
        setupUI()
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    func focusQuickAdd() {
        window?.makeFirstResponder(quickTitleField)
    }

    private func setupUI() {
        titleLabel.font = PomodoroTypography.pageTitle
        addCircleButton.cornerRadius = 22
        addCircleButton.toolTip = "Neue Aufgabe"
        addCircleButton.onClick = { [weak self] in self?.presentNewTaskSheet() }

        let headerRow = NSStackView(views: [titleLabel, NSView(), addCircleButton])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(headerRow)

        segmented.onSelect = { [weak self] idx in
            self?.showCalendar = (idx == 1)
            self?.refresh()
        }
        addSubview(segmented)

        // Setup composer controls once
        quickTitleField.isBordered = false
        quickTitleField.drawsBackground = false
        quickTitleField.focusRingType = .none
        quickTitleField.font = PomodoroTypography.body
        quickTitleField.placeholderString = "Aufgabe hinzufügen"
        quickTitleField.target = self
        quickTitleField.action = #selector(quickAddSubmit)
        quickTitleField.setContentHuggingPriority(.defaultLow, for: .horizontal)

        quickAddSendBtn.cornerRadius = 16
        quickAddSendBtn.onClick = { [weak self] in self?.quickAddSubmit() }

        let compInner = NSStackView(views: [quickTitleField, quickAddSendBtn])
        compInner.orientation = .horizontal
        compInner.alignment = .centerY
        compInner.spacing = 8
        compInner.translatesAutoresizingMaskIntoConstraints = false
        composerCard.addSubview(compInner)
        NSLayoutConstraint.activate([
            composerCard.heightAnchor.constraint(equalToConstant: 52),
            quickAddSendBtn.widthAnchor.constraint(equalToConstant: 32),
            quickAddSendBtn.heightAnchor.constraint(equalToConstant: 32),
            compInner.leadingAnchor.constraint(equalTo: composerCard.leadingAnchor, constant: 18),
            compInner.trailingAnchor.constraint(equalTo: composerCard.trailingAnchor, constant: -10),
            compInner.centerYAnchor.constraint(equalTo: composerCard.centerYAnchor)
        ])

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
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            addCircleButton.widthAnchor.constraint(equalToConstant: 44),
            addCircleButton.heightAnchor.constraint(equalToConstant: 44),

            headerRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            headerRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            headerRow.topAnchor.constraint(equalTo: topAnchor, constant: 8),

            segmented.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            segmented.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            segmented.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: 12),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 12),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            docView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            contentStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor, constant: -16),
            contentStack.topAnchor.constraint(equalTo: docView.topAnchor, constant: 2),
            contentStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -18)
        ])
    }

    func refresh() {
        let p = state.palette
        let glass = state.settings.glassEffectsEnabled

        titleLabel.textColor = p.fg
        addCircleButton.palette = p
        segmented.palette = p
        segmented.isGlassEnabled = glass
        segmented.selectedIndex = showCalendar ? 1 : 0

        composerCard.palette = p
        composerCard.isGlassEnabled = glass
        quickTitleField.textColor = p.fg
        quickAddSendBtn.palette = p

        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if showCalendar {
            buildCalendarContent()
        } else {
            buildListContent()
        }
    }

    private func buildListContent() {
        let p = state.palette
        let glass = state.settings.glassEffectsEnabled
        let todayKey = PomodoroDate.todayDateKey()

        // 1. Composer glass card
        contentStack.addArrangedSubview(composerCard)
        composerCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        // 2. Tag filter chips row
        let filterScroll = NSScrollView()
        filterScroll.drawsBackground = false
        filterScroll.hasHorizontalScroller = false
        filterScroll.translatesAutoresizingMaskIntoConstraints = false
        let chipRow = NSStackView()
        chipRow.orientation = .horizontal
        chipRow.alignment = .centerY
        chipRow.spacing = 8
        chipRow.translatesAutoresizingMaskIntoConstraints = false

        let allBtn = PillButton(title: "Alle", style: selectedTagFilterId == nil ? .primary : .secondary) { [weak self] in
            self?.selectedTagFilterId = nil
            self?.refresh()
        }
        allBtn.palette = p
        allBtn.cornerRadius = 18
        allBtn.font = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
        chipRow.addArrangedSubview(allBtn)

        for tag in state.activeTags {
            let isSel = (selectedTagFilterId == tag.id)
            let chip = PillButton(title: tag.name, style: isSel ? .primary : .secondary) { [weak self] in
                self?.selectedTagFilterId = isSel ? nil : tag.id
                self?.refresh()
            }
            chip.palette = p
            chip.cornerRadius = 18
            chip.font = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
            chipRow.addArrangedSubview(chip)
        }
        filterScroll.documentView = chipRow
        contentStack.addArrangedSubview(filterScroll)
        NSLayoutConstraint.activate([
            filterScroll.widthAnchor.constraint(equalTo: contentStack.widthAnchor),
            filterScroll.heightAnchor.constraint(equalToConstant: 40)
        ])

        // 3. Task sections
        let sections = TaskRecurrence.groupTasks(state.tasks, todayKey: todayKey, tagFilterId: selectedTagFilterId)
        let openSections = sections.filter { $0.kind != .completed }
        let completedSection = sections.first { $0.kind == .completed }
        let lookup = TaskRecurrence.completionLookup(state.occurrenceCompletions)

        if openSections.isEmpty && completedSection == nil {
            let empty = NSTextField(labelWithString: "Noch keine Aufgaben. Tippe oben einen Titel ein.")
            empty.font = PomodoroTypography.body
            empty.textColor = p.muted
            contentStack.addArrangedSubview(empty)
            return
        }

        for section in openSections {
            let headerLbl = NSTextField(labelWithString: "\(section.kind.title) · \(section.tasks.count)")
            headerLbl.font = PomodoroTypography.sectionTitle
            headerLbl.textColor = p.sub

            var headerViews: [NSView] = [headerLbl, NSView()]
            if section.kind == .overdue {
                let moveBtn = PillButton(title: "Alle auf heute", style: .subtle) { [weak self] in
                    self?.moveTasksToToday(section.tasks)
                }
                moveBtn.palette = p
                moveBtn.font = NSFont.systemFont(ofSize: 13, weight: .bold)
                headerViews.append(moveBtn)
            }
            let sectionHeader = NSStackView(views: headerViews)
            sectionHeader.orientation = .horizontal
            sectionHeader.alignment = .centerY
            sectionHeader.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 0, right: 8)
            contentStack.addArrangedSubview(sectionHeader)
            sectionHeader.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let card = makeTasksGlassCard(tasks: section.tasks, occurrenceDate: todayKey, lookup: lookup, palette: p, glass: glass)
            contentStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        }

        // 4. Collapsible Erledigt pill
        if let done = completedSection, !done.tasks.isEmpty {
            let toggleCard = GlassCardView(cornerRadius: 25)
            toggleCard.palette = p
            toggleCard.isGlassEnabled = glass
            toggleCard.translatesAutoresizingMaskIntoConstraints = false

            let toggleBtn = PillButton(
                title: "Erledigt  (\(done.tasks.count))",
                icon: VectorIcons.icon(showCompleted ? .chevronUp : .chevronDown, size: 13),
                style: .subtle
            ) { [weak self] in
                self?.showCompleted.toggle()
                self?.refresh()
            }
            toggleBtn.palette = p
            toggleBtn.allowsHorizontalExpansion = true
            toggleBtn.translatesAutoresizingMaskIntoConstraints = false
            toggleCard.addSubview(toggleBtn)
            NSLayoutConstraint.activate([
                toggleCard.heightAnchor.constraint(equalToConstant: 50),
                toggleBtn.leadingAnchor.constraint(equalTo: toggleCard.leadingAnchor, constant: 8),
                toggleBtn.trailingAnchor.constraint(equalTo: toggleCard.trailingAnchor, constant: -8),
                toggleBtn.centerYAnchor.constraint(equalTo: toggleCard.centerYAnchor)
            ])
            contentStack.addArrangedSubview(toggleCard)
            toggleCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            if showCompleted {
                let card = makeTasksGlassCard(tasks: done.tasks, occurrenceDate: todayKey, lookup: lookup, palette: p, glass: glass)
                contentStack.addArrangedSubview(card)
                card.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
            }
        }
    }

    private func makeTasksGlassCard(
        tasks: [PomodoroTask],
        occurrenceDate: String,
        lookup: [String: TaskOccurrenceCompletion],
        palette p: PomodoroPalette,
        glass: Bool
    ) -> NSView {
        let card = GlassCardView(cornerRadius: 26)
        card.palette = p
        card.isGlassEnabled = glass
        card.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -4)
        ])

        for (idx, task) in tasks.enumerated() {
            if idx > 0 {
                let sep = NSView()
                sep.wantsLayer = true
                sep.layer?.backgroundColor = p.hairline.cgColor
                sep.translatesAutoresizingMaskIntoConstraints = false
                stack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
                sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
            }
            let isDone = TaskRecurrence.isCompleted(task, on: occurrenceDate, lookup: lookup)
            let row = makeWebTaskRow(task: task, isDone: isDone, occurrenceDate: occurrenceDate)
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return card
    }

    private func makeWebTaskRow(task: PomodoroTask, isDone: Bool, occurrenceDate: String) -> NSView {
        let p = state.palette
        let checkBtn = PillButton(
            icon: VectorIcons.icon(isDone ? .check : .circle, size: 16),
            style: isDone ? .primary : .subtle
        ) { [weak self] in
            self?.state.toggleTaskCompletion(task, on: occurrenceDate)
        }
        checkBtn.palette = p
        checkBtn.cornerRadius = 13
        checkBtn.widthAnchor.constraint(equalToConstant: 26).isActive = true
        checkBtn.heightAnchor.constraint(equalToConstant: 26).isActive = true

        let titleField = NSTextField(labelWithString: task.title)
        titleField.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        titleField.textColor = isDone ? p.muted : p.fg
        titleField.lineBreakMode = .byTruncatingTail

        let tag = state.tag(by: task.tagId)
        let dot = ColorDotView(diameter: 8, color: tag.flatMap { NSColor.fromHex($0.color) } ?? p.muted)
        var metaParts = [tag?.name ?? "Allgemein"]
        if TaskRecurrence.isRecurring(task) {
            metaParts.append(TaskRecurrence.formatDays(task.recurrenceDays))
        } else if let date = task.date {
            metaParts.append(PomodoroDate.formatShortDateLabel(date))
        }
        let metaField = NSTextField(labelWithString: metaParts.joined(separator: " · "))
        metaField.font = PomodoroTypography.meta
        metaField.textColor = p.sub

        let metaRow = NSStackView(views: [dot, metaField])
        metaRow.orientation = .horizontal
        metaRow.alignment = .centerY
        metaRow.spacing = 6

        let textStack = NSStackView(views: [titleField, metaRow])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2

        let playBtn = PillButton(icon: VectorIcons.icon(.play, size: 12), style: .secondary) { [weak self] in
            self?.state.startFocusOnTask(task.id)
            self?.onStartFocusTask?(task.id)
        }
        playBtn.palette = p
        playBtn.cornerRadius = 14
        playBtn.toolTip = "Im Timer fokussieren"
        playBtn.isHidden = isDone
        playBtn.widthAnchor.constraint(equalToConstant: 28).isActive = true
        playBtn.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let editBtn = PillButton(icon: VectorIcons.icon(.edit, size: 13), style: .subtle) { [weak self] in
            self?.presentEditTaskSheet(task)
        }
        editBtn.palette = p
        editBtn.cornerRadius = 14
        editBtn.widthAnchor.constraint(equalToConstant: 28).isActive = true
        editBtn.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let row = NSStackView(views: [checkBtn, textStack, NSView(), playBtn, editBtn])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.edgeInsets = NSEdgeInsets(top: 10, left: 6, bottom: 10, right: 4)
        return row
    }

    // MARK: - Month Calendar View

    private func buildCalendarContent() {
        let p = state.palette
        let glass = state.settings.glassEffectsEnabled
        let todayKey = PomodoroDate.todayDateKey()
        let monthStart = PomodoroDate.monthStart(for: calendarMonthAnchor)
        let monthEnd = PomodoroDate.monthEnd(for: calendarMonthAnchor)
        let lookup = TaskRecurrence.completionLookup(state.occurrenceCompletions)
        let filteredTasks = state.tasks.filter { !$0.isDeleted }
        let occurrences = TaskRecurrence.resolvedOccurrences(
            tasks: filteredTasks,
            from: PomodoroDate.formatDateKey(monthStart),
            to: PomodoroDate.formatDateKey(monthEnd),
            lookup: lookup
        )
        var counts: [String: Int] = [:]
        for occ in occurrences { counts[occ.occurrenceDate, default: 0] += 1 }

        let calCard = GlassCardView(cornerRadius: 26)
        calCard.palette = p
        calCard.isGlassEnabled = glass
        calCard.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(calCard)
        calCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        let prevBtn = PillButton(icon: VectorIcons.icon(.chevronLeft, size: 14), style: .subtle) { [weak self] in
            guard let self = self else { return }
            self.calendarMonthAnchor = StatsCalculator.shiftAnchor(period: .month, anchor: self.calendarMonthAnchor, direction: -1)
            self.refresh()
        }
        prevBtn.palette = p
        let nextBtn = PillButton(icon: VectorIcons.icon(.chevronRight, size: 14), style: .subtle) { [weak self] in
            guard let self = self else { return }
            self.calendarMonthAnchor = StatsCalculator.shiftAnchor(period: .month, anchor: self.calendarMonthAnchor, direction: 1)
            self.refresh()
        }
        nextBtn.palette = p
        let monthTitle = NSTextField(labelWithString: StatsCalculator.formatRangeLabel(period: .month, anchor: monthStart, todayKey: todayKey))
        monthTitle.font = PomodoroTypography.cardTitle
        monthTitle.textColor = p.fg

        let navRow = NSStackView(views: [prevBtn, NSView(), monthTitle, NSView(), nextBtn])
        navRow.orientation = .horizontal
        navRow.alignment = .centerY

        let wdRow = NSStackView()
        wdRow.orientation = .horizontal
        wdRow.distribution = .fillEqually
        for wd in ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"] {
            let lbl = NSTextField(labelWithString: wd)
            lbl.font = PomodoroTypography.micro
            lbl.alignment = .center
            lbl.textColor = p.muted
            wdRow.addArrangedSubview(lbl)
        }

        let cal = PomodoroDate.calendar
        let firstWd = cal.component(.weekday, from: monthStart)
        let blanks = (firstWd == 1) ? 6 : (firstWd - 2)
        let numDays = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30

        let weeksStack = NSStackView()
        weeksStack.orientation = .vertical
        weeksStack.spacing = 4
        var cell = 0
        var d = 1
        while d <= numDays {
            let row = NSStackView()
            row.orientation = .horizontal
            row.distribution = .fillEqually
            row.spacing = 4
            for _ in 0..<7 {
                if cell < blanks || d > numDays {
                    row.addArrangedSubview(NSView())
                } else {
                    let dayNum = d
                    let key = PomodoroDate.formatDateKey(PomodoroDate.addDays(to: monthStart, days: dayNum - 1))
                    let hasTasks = (counts[key] ?? 0) > 0
                    let isSel = (key == selectedCalendarDateKey)
                    let isToday = (key == todayKey)
                    let btn = PillButton(title: hasTasks ? "\(dayNum)•" : "\(dayNum)", style: isSel ? .primary : (isToday ? .secondary : .subtle)) { [weak self] in
                        self?.selectedCalendarDateKey = key
                        self?.refresh()
                    }
                    btn.palette = p
                    btn.cornerRadius = 16
                    btn.allowsHorizontalExpansion = true
                    row.addArrangedSubview(btn)
                    d += 1
                }
                cell += 1
            }
            weeksStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: weeksStack.widthAnchor).isActive = true
        }

        let inner = NSStackView(views: [navRow, wdRow, weeksStack])
        inner.orientation = .vertical
        inner.alignment = .leading
        inner.spacing = 10
        inner.translatesAutoresizingMaskIntoConstraints = false
        calCard.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.leadingAnchor.constraint(equalTo: calCard.leadingAnchor, constant: 16),
            inner.trailingAnchor.constraint(equalTo: calCard.trailingAnchor, constant: -16),
            inner.topAnchor.constraint(equalTo: calCard.topAnchor, constant: 14),
            inner.bottomAnchor.constraint(equalTo: calCard.bottomAnchor, constant: -14),
            navRow.widthAnchor.constraint(equalTo: inner.widthAnchor),
            wdRow.widthAnchor.constraint(equalTo: inner.widthAnchor),
            weeksStack.widthAnchor.constraint(equalTo: inner.widthAnchor)
        ])

        let dayOccs = TaskRecurrence.resolvedOccurrences(tasks: filteredTasks, for: selectedCalendarDateKey, lookup: lookup)
        let prefix = selectedCalendarDateKey == todayKey ? "Heute · " : ""
        let dayHdr = NSTextField(labelWithString: "\(prefix)\(PomodoroDate.formatShortDateLabel(selectedCalendarDateKey)) · \(dayOccs.count)")
        dayHdr.font = PomodoroTypography.sectionTitle
        dayHdr.textColor = p.sub
        contentStack.addArrangedSubview(dayHdr)

        if !dayOccs.isEmpty {
            let card = makeTasksGlassCard(tasks: dayOccs.map { $0.task }, occurrenceDate: selectedCalendarDateKey, lookup: lookup, palette: p, glass: glass)
            contentStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        }
    }

    // MARK: - Actions & Sheets

    @objc private func quickAddSubmit() {
        let title = quickTitleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        state.createTask(title: title, date: nil, tagId: selectedTagFilterId ?? PomodoroConstants.generalTagID)
        quickTitleField.stringValue = ""
    }

    private func moveTasksToToday(_ tasks: [PomodoroTask]) {
        let todayKey = PomodoroDate.todayDateKey()
        for var t in tasks {
            t.date = todayKey
            state.updateTask(t)
        }
        state.postToast("\(tasks.count) \(tasks.count == 1 ? "Aufgabe" : "Aufgaben") auf heute verschoben")
    }

    private func presentNewTaskSheet() {
        let alert = NSAlert()
        alert.messageText = "Neue Aufgabe"
        alert.addButton(withTitle: "Erstellen")
        alert.addButton(withTitle: "Abbrechen")

        let titleField = NSTextField()
        titleField.placeholderString = "Titel"
        let dateField = NSTextField(string: PomodoroDate.todayDateKey())
        dateField.placeholderString = "JJJJ-MM-TT (leer = ohne Datum)"
        let tagPop = NSPopUpButton(frame: .zero, pullsDown: false)
        let activeTags = state.activeTags
        for t in activeTags { tagPop.addItem(withTitle: t.name) }

        let form = NSStackView(views: [
            NSTextField(labelWithString: "Titel:"), titleField,
            NSTextField(labelWithString: "Tag:"), tagPop,
            NSTextField(labelWithString: "Datum (JJJJ-MM-TT):"), dateField
        ])
        form.orientation = .vertical
        form.alignment = .leading
        form.spacing = 6
        form.frame = NSRect(x: 0, y: 0, width: 320, height: 155)
        for v in [titleField, dateField, tagPop] { v.widthAnchor.constraint(equalToConstant: 310).isActive = true }
        alert.accessoryView = form

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] resp in
            guard let self = self, resp == .alertFirstButtonReturn else { return }
            let rawDate = dateField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let dateKey: String? = rawDate.isEmpty ? nil : (PomodoroDate.parseDateKey(rawDate) != nil ? rawDate : PomodoroDate.todayDateKey())
            let tagId = (tagPop.indexOfSelectedItem >= 0 && tagPop.indexOfSelectedItem < activeTags.count)
                ? activeTags[tagPop.indexOfSelectedItem].id
                : PomodoroConstants.generalTagID
            self.state.createTask(title: titleField.stringValue, date: dateKey, tagId: tagId)
        }
        if let win = window { alert.beginSheetModal(for: win, completionHandler: handle) }
        else { handle(alert.runModal()) }
    }

    private func presentEditTaskSheet(_ task: PomodoroTask) {
        let alert = NSAlert()
        alert.messageText = "Aufgabe bearbeiten"
        alert.addButton(withTitle: "Sichern")
        alert.addButton(withTitle: "Abbrechen")
        alert.addButton(withTitle: "Löschen")

        let titleField = NSTextField(string: task.title)
        let dateField = NSTextField(string: task.date ?? "")
        dateField.placeholderString = "JJJJ-MM-TT (leer = ohne Datum)"

        let tagPop = NSPopUpButton(frame: .zero, pullsDown: false)
        let activeTags = state.activeTags
        for t in activeTags { tagPop.addItem(withTitle: t.name) }
        if let idx = activeTags.firstIndex(where: { $0.id == task.tagId }) { tagPop.selectItem(at: idx) }

        let weeklyCheck = NSButton(checkboxWithTitle: "Wöchentlich wiederholen", target: nil, action: nil)
        weeklyCheck.state = TaskRecurrence.isRecurring(task) ? .on : .off

        let dayRow = NSStackView()
        dayRow.orientation = .horizontal
        dayRow.spacing = 4
        var dayButtons: [(Int, NSButton)] = []
        for wd in TaskRecurrence.weekdayOrder {
            let b = NSButton(checkboxWithTitle: TaskRecurrence.weekdayLabel(wd), target: nil, action: nil)
            b.state = task.recurrenceDays.contains(wd) ? .on : .off
            dayButtons.append((wd, b))
            dayRow.addArrangedSubview(b)
        }

        let form = NSStackView(views: [
            NSTextField(labelWithString: "Titel:"), titleField,
            NSTextField(labelWithString: "Tag:"), tagPop,
            NSTextField(labelWithString: "Datum (JJJJ-MM-TT):"), dateField,
            weeklyCheck, dayRow
        ])
        form.orientation = .vertical
        form.alignment = .leading
        form.spacing = 6
        form.frame = NSRect(x: 0, y: 0, width: 340, height: 215)
        for v in [titleField, dateField, tagPop] { v.widthAnchor.constraint(equalToConstant: 330).isActive = true }
        alert.accessoryView = form

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] resp in
            guard let self = self else { return }
            if resp == .alertThirdButtonReturn {
                self.state.deleteTask(task)
                return
            }
            guard resp == .alertFirstButtonReturn else { return }
            let newTitle = titleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !newTitle.isEmpty else { return }
            let rawDate = dateField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let validDate: String? = rawDate.isEmpty ? nil : (PomodoroDate.parseDateKey(rawDate) != nil ? rawDate : task.date)
            let chosenTagId = (tagPop.indexOfSelectedItem >= 0 && tagPop.indexOfSelectedItem < activeTags.count)
                ? activeTags[tagPop.indexOfSelectedItem].id
                : task.tagId
            let chosenDays = dayButtons.filter { $0.1.state == .on }.map { $0.0 }
            let isWeekly = weeklyCheck.state == .on && !chosenDays.isEmpty

            var updated = task
            updated.title = newTitle
            updated.tagId = chosenTagId
            updated.date = isWeekly ? (validDate ?? PomodoroDate.todayDateKey()) : validDate
            updated.recurrenceType = isWeekly ? .weekly : .none
            updated.recurrenceDays = isWeekly ? TaskRecurrence.sortWeekdays(chosenDays) : []
            self.state.updateTask(updated)
        }
        if let win = window { alert.beginSheetModal(for: win, completionHandler: handle) }
        else { handle(alert.runModal()) }
    }
}
