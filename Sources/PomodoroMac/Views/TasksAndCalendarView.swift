import AppKit
import PomodoroCore

/// Tasks list (grouped by due date & recurrence) + interactive Month Calendar tab + Task Editor sheet.
final class TasksAndCalendarView: NSView {
    private let state: AppState
    var onStartFocusTask: ((String) -> Void)?

    private var showCalendar = false
    private var selectedTagFilterId: String? = nil
    private var calendarMonthAnchor: Date = PomodoroDate.monthStart()
    private var selectedCalendarDateKey: String = PomodoroDate.todayDateKey()

    private let headerStack = NSStackView()
    private let titleLabel = NSTextField(labelWithString: "Aufgaben")
    private let viewSegmented = NSSegmentedControl(labels: ["Liste", "Kalender"], trackingMode: .selectOne, target: nil, action: nil)

    // Quick composer card
    private let composerCard = GlassCardView(cornerRadius: 14)
    private let quickTitleField = NSTextField()
    private let quickTagPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let quickDatePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let quickAddButton = PillButton(title: "Hinzufügen", icon: VectorIcons.icon(.plus, size: 13), style: .primary)
    private var quickTagIds: [String] = []

    // Tag filter row
    private let filterRow = NSStackView()

    // Scroll content
    private let scrollView = NSScrollView()
    private let contentStack = NSStackView()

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
        viewSegmented.selectedSegment = 0
        viewSegmented.target = self
        viewSegmented.action = #selector(viewModeChanged)

        headerStack.orientation = .horizontal
        headerStack.alignment = .centerY
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        headerStack.addArrangedSubview(titleLabel)
        headerStack.addArrangedSubview(NSView())
        headerStack.addArrangedSubview(viewSegmented)
        addSubview(headerStack)

        // Composer
        composerCard.translatesAutoresizingMaskIntoConstraints = false
        addSubview(composerCard)

        quickTitleField.placeholderString = "Neue Aufgabe hinzufügen…"
        quickTitleField.font = PomodoroTypography.body
        quickTitleField.target = self
        quickTitleField.action = #selector(quickAddSubmit)
        quickTitleField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        quickTitleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        quickDatePopup.addItems(withTitles: ["Heute", "Morgen", "In 3 Tagen", "Ohne Datum"])
        quickAddButton.onClick = { [weak self] in self?.quickAddSubmit() }

        let compRow = NSStackView(views: [quickTitleField, quickTagPopup, quickDatePopup, quickAddButton])
        compRow.orientation = .horizontal
        compRow.alignment = .centerY
        compRow.spacing = 8
        compRow.translatesAutoresizingMaskIntoConstraints = false
        composerCard.addSubview(compRow)

        filterRow.orientation = .horizontal
        filterRow.alignment = .centerY
        filterRow.spacing = 6
        filterRow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(filterRow)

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
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            headerStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            headerStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            headerStack.topAnchor.constraint(equalTo: topAnchor, constant: 20),

            composerCard.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            composerCard.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            composerCard.topAnchor.constraint(equalTo: headerStack.bottomAnchor, constant: 14),

            compRow.leadingAnchor.constraint(equalTo: composerCard.leadingAnchor, constant: 14),
            compRow.trailingAnchor.constraint(equalTo: composerCard.trailingAnchor, constant: -14),
            compRow.topAnchor.constraint(equalTo: composerCard.topAnchor, constant: 10),
            compRow.bottomAnchor.constraint(equalTo: composerCard.bottomAnchor, constant: -10),
            quickTagPopup.widthAnchor.constraint(lessThanOrEqualToConstant: 145),
            quickDatePopup.widthAnchor.constraint(lessThanOrEqualToConstant: 120),

            filterRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            filterRow.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24),
            filterRow.topAnchor.constraint(equalTo: composerCard.bottomAnchor, constant: 10),

            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: filterRow.bottomAnchor, constant: 10),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            docView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            contentStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor, constant: 24),
            contentStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor, constant: -24),
            contentStack.topAnchor.constraint(equalTo: docView.topAnchor, constant: 6),
            contentStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -24)
        ])
    }

    func refresh() {
        let p = state.palette
        titleLabel.textColor = p.fg
        composerCard.palette = p
        composerCard.isGlassEnabled = state.settings.glassEffectsEnabled
        quickAddButton.palette = p

        // Quick tag popup
        let prevSelected = quickTagPopup.indexOfSelectedItem >= 0 && quickTagPopup.indexOfSelectedItem < quickTagIds.count
            ? quickTagIds[quickTagPopup.indexOfSelectedItem]
            : PomodoroConstants.generalTagID
        quickTagPopup.removeAllItems()
        quickTagIds = []
        for tag in state.activeTags {
            quickTagIds.append(tag.id)
            quickTagPopup.addItem(withTitle: tag.name)
        }
        if let idx = quickTagIds.firstIndex(of: prevSelected) {
            quickTagPopup.selectItem(at: idx)
        }

        // Tag filter chips
        filterRow.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let allChip = PillButton(title: "Alle", style: selectedTagFilterId == nil ? .primary : .secondary) { [weak self] in
            self?.selectedTagFilterId = nil
            self?.refresh()
        }
        allChip.palette = p
        allChip.cornerRadius = 14
        filterRow.addArrangedSubview(allChip)

        for tag in state.activeTags.prefix(6) {
            let chip = PillButton(title: tag.name, style: selectedTagFilterId == tag.id ? .primary : .secondary) { [weak self] in
                self?.selectedTagFilterId = (self?.selectedTagFilterId == tag.id) ? nil : tag.id
                self?.refresh()
            }
            chip.palette = p
            chip.cornerRadius = 14
            filterRow.addArrangedSubview(chip)
        }

        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if showCalendar {
            buildCalendarContent()
        } else {
            buildListContent()
        }
    }

    private func buildListContent() {
        let p = state.palette
        let todayKey = PomodoroDate.todayDateKey()
        let sections = TaskRecurrence.groupTasks(state.tasks, todayKey: todayKey, tagFilterId: selectedTagFilterId)
        let lookup = TaskRecurrence.completionLookup(state.occurrenceCompletions)

        if sections.isEmpty {
            let empty = NSTextField(labelWithString: "Keine Aufgaben vorhanden. Oben kannst du direkt eine Aufgabe anlegen.")
            empty.font = PomodoroTypography.body
            empty.textColor = p.muted
            contentStack.addArrangedSubview(empty)
            return
        }

        for section in sections {
            let heading = NSTextField(labelWithString: "\(section.kind.title) (\(section.tasks.count))")
            heading.font = PomodoroTypography.sectionTitle
            heading.textColor = section.kind == .overdue ? p.danger : p.sub
            contentStack.addArrangedSubview(heading)

            let card = GlassCardView(cornerRadius: 14)
            card.palette = p
            card.isGlassEnabled = state.settings.glassEffectsEnabled
            card.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let rowsStack = NSStackView()
            rowsStack.orientation = .vertical
            rowsStack.alignment = .leading
            rowsStack.spacing = 0
            rowsStack.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(rowsStack)

            NSLayoutConstraint.activate([
                rowsStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                rowsStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                rowsStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 6),
                rowsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -6)
            ])

            for (idx, task) in section.tasks.enumerated() {
                let isDone = TaskRecurrence.isCompleted(task, on: todayKey, lookup: lookup)
                let row = makeTaskRow(task: task, isDone: isDone, occurrenceDate: todayKey)
                rowsStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true

                if idx < section.tasks.count - 1 {
                    let sep = NSView()
                    sep.wantsLayer = true
                    sep.layer?.backgroundColor = p.hairline.cgColor
                    sep.translatesAutoresizingMaskIntoConstraints = false
                    rowsStack.addArrangedSubview(sep)
                    sep.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
                    sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
                }
            }
        }
    }

    private func makeTaskRow(task: PomodoroTask, isDone: Bool, occurrenceDate: String) -> NSView {
        let p = state.palette
        let checkBtn = PillButton(
            icon: VectorIcons.icon(isDone ? .check : .circle, size: 14),
            style: isDone ? .accent : .subtle
        ) { [weak self] in
            self?.state.toggleTaskCompletion(task, on: occurrenceDate)
        }
        checkBtn.palette = p
        checkBtn.cornerRadius = 12
        checkBtn.widthAnchor.constraint(equalToConstant: 28).isActive = true
        checkBtn.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let titleField = NSTextField(labelWithString: task.title)
        titleField.font = PomodoroTypography.bodyMedium
        titleField.textColor = isDone ? p.muted : p.fg
        titleField.lineBreakMode = .byTruncatingTail

        let tag = state.tag(by: task.tagId)
        let dot = ColorDotView(diameter: 8, color: tag.flatMap { NSColor.fromHex($0.color) } ?? p.accent)

        var metaParts = [tag?.name ?? "Allgemein"]
        if TaskRecurrence.isRecurring(task) {
            metaParts.append("Wöchentlich: \(TaskRecurrence.formatDays(task.recurrenceDays))")
        } else if let date = task.date {
            metaParts.append(PomodoroDate.formatShortDateLabel(date))
        }
        let metaField = NSTextField(labelWithString: metaParts.joined(separator: " · "))
        metaField.font = PomodoroTypography.meta
        metaField.textColor = p.muted

        let metaRow = NSStackView(views: [dot, metaField])
        metaRow.orientation = .horizontal
        metaRow.alignment = .centerY
        metaRow.spacing = 6

        let textStack = NSStackView(views: [titleField, metaRow])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2

        let focusBtn = PillButton(title: "Fokus", icon: VectorIcons.icon(.play, size: 11), style: .secondary) { [weak self] in
            self?.state.startFocusOnTask(task.id)
            self?.onStartFocusTask?(task.id)
        }
        focusBtn.palette = p
        focusBtn.cornerRadius = 8
        focusBtn.isHidden = isDone

        let editBtn = PillButton(icon: VectorIcons.icon(.edit, size: 13), style: .subtle) { [weak self] in
            self?.presentEditTaskSheet(task)
        }
        editBtn.palette = p
        editBtn.cornerRadius = 8

        let row = NSStackView(views: [checkBtn, textStack, NSView(), focusBtn, editBtn])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        row.edgeInsets = NSEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
        return row
    }

    // MARK: - Month Calendar View

    private func buildCalendarContent() {
        let p = state.palette
        let todayKey = PomodoroDate.todayDateKey()
        let monthStart = PomodoroDate.monthStart(for: calendarMonthAnchor)
        let monthEnd = PomodoroDate.monthEnd(for: calendarMonthAnchor)
        let startKey = PomodoroDate.formatDateKey(monthStart)
        let endKey = PomodoroDate.formatDateKey(monthEnd)
        let lookup = TaskRecurrence.completionLookup(state.occurrenceCompletions)

        let filteredTasks = state.tasks.filter { !$0.isDeleted && (selectedTagFilterId == nil || $0.tagId == selectedTagFilterId) }
        let occurrences = TaskRecurrence.resolvedOccurrences(tasks: filteredTasks, from: startKey, to: endKey, lookup: lookup)
        var countsByDate: [String: Int] = [:]
        for occ in occurrences { countsByDate[occ.occurrenceDate, default: 0] += 1 }

        let calCard = GlassCardView(cornerRadius: 16)
        calCard.palette = p
        calCard.isGlassEnabled = state.settings.glassEffectsEnabled
        calCard.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(calCard)
        calCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

        let prevBtn = PillButton(icon: VectorIcons.icon(.chevronLeft, size: 14), style: .secondary) { [weak self] in
            guard let self = self else { return }
            self.calendarMonthAnchor = StatsCalculator.shiftAnchor(period: .month, anchor: self.calendarMonthAnchor, direction: -1)
            self.refresh()
        }
        prevBtn.palette = p
        let nextBtn = PillButton(icon: VectorIcons.icon(.chevronRight, size: 14), style: .secondary) { [weak self] in
            guard let self = self else { return }
            self.calendarMonthAnchor = StatsCalculator.shiftAnchor(period: .month, anchor: self.calendarMonthAnchor, direction: 1)
            self.refresh()
        }
        nextBtn.palette = p
        let monthTitle = NSTextField(labelWithString: StatsCalculator.formatRangeLabel(period: .month, anchor: monthStart, todayKey: todayKey))
        monthTitle.font = PomodoroTypography.sectionTitle
        monthTitle.textColor = p.fg

        let navRow = NSStackView(views: [prevBtn, monthTitle, nextBtn])
        navRow.orientation = .horizontal
        navRow.alignment = .centerY
        navRow.spacing = 12

        // Weekday header
        let weekdayHeader = NSStackView()
        weekdayHeader.orientation = .horizontal
        weekdayHeader.distribution = .fillEqually
        weekdayHeader.spacing = 4
        for wd in ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"] {
            let lbl = NSTextField(labelWithString: wd)
            lbl.font = PomodoroTypography.micro
            lbl.alignment = .center
            lbl.textColor = p.muted
            weekdayHeader.addArrangedSubview(lbl)
        }

        let cal = PomodoroDate.calendar
        let firstWeekday = cal.component(.weekday, from: monthStart) // 1=Sun, 2=Mon..7=Sat
        let leadingBlanks = (firstWeekday == 1) ? 6 : (firstWeekday - 2)
        let daysInMonth = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30

        let weeksStack = NSStackView()
        weeksStack.orientation = .vertical
        weeksStack.spacing = 4

        var cellIndex = 0
        var dayNum = 1
        while dayNum <= daysInMonth {
            let weekRow = NSStackView()
            weekRow.orientation = .horizontal
            weekRow.distribution = .fillEqually
            weekRow.spacing = 4
            for _ in 0..<7 {
                if cellIndex < leadingBlanks || dayNum > daysInMonth {
                    weekRow.addArrangedSubview(NSView())
                } else {
                    let currentDay = dayNum
                    let dateObj = PomodoroDate.addDays(to: monthStart, days: currentDay - 1)
                    let key = PomodoroDate.formatDateKey(dateObj)
                    let count = countsByDate[key] ?? 0
                    let isSelected = (key == selectedCalendarDateKey)
                    let isToday = (key == todayKey)
                    let label = count > 0 ? "\(currentDay) · \(count)" : "\(currentDay)"
                    let btn = PillButton(title: label, style: isSelected ? .primary : (isToday ? .accent : .subtle)) { [weak self] in
                        self?.selectedCalendarDateKey = key
                        self?.refresh()
                    }
                    btn.palette = p
                    btn.cornerRadius = 8
                    weekRow.addArrangedSubview(btn)
                    dayNum += 1
                }
                cellIndex += 1
            }
            weeksStack.addArrangedSubview(weekRow)
            weekRow.widthAnchor.constraint(equalTo: weeksStack.widthAnchor).isActive = true
        }

        let calInner = NSStackView(views: [navRow, weekdayHeader, weeksStack])
        calInner.orientation = .vertical
        calInner.alignment = .leading
        calInner.spacing = 10
        calInner.translatesAutoresizingMaskIntoConstraints = false
        calCard.addSubview(calInner)

        NSLayoutConstraint.activate([
            calInner.leadingAnchor.constraint(equalTo: calCard.leadingAnchor, constant: 16),
            calInner.trailingAnchor.constraint(equalTo: calCard.trailingAnchor, constant: -16),
            calInner.topAnchor.constraint(equalTo: calCard.topAnchor, constant: 14),
            calInner.bottomAnchor.constraint(equalTo: calCard.bottomAnchor, constant: -14),
            weekdayHeader.widthAnchor.constraint(equalTo: calInner.widthAnchor),
            weeksStack.widthAnchor.constraint(equalTo: calInner.widthAnchor)
        ])

        // Selected Day Tasks
        let dayHeader = NSTextField(labelWithString: "Aufgaben am \(PomodoroDate.formatShortDateLabel(selectedCalendarDateKey))")
        dayHeader.font = PomodoroTypography.sectionTitle
        dayHeader.textColor = p.sub
        contentStack.addArrangedSubview(dayHeader)

        let dayOccs = TaskRecurrence.resolvedOccurrences(tasks: filteredTasks, for: selectedCalendarDateKey, lookup: lookup)
        if dayOccs.isEmpty {
            let empty = NSTextField(labelWithString: "Keine Aufgaben für diesen Tag geplant.")
            empty.font = PomodoroTypography.body
            empty.textColor = p.muted
            contentStack.addArrangedSubview(empty)
        } else {
            let listCard = GlassCardView(cornerRadius: 14)
            listCard.palette = p
            listCard.isGlassEnabled = state.settings.glassEffectsEnabled
            listCard.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(listCard)
            listCard.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true

            let s = NSStackView()
            s.orientation = .vertical
            s.spacing = 0
            s.translatesAutoresizingMaskIntoConstraints = false
            listCard.addSubview(s)
            NSLayoutConstraint.activate([
                s.leadingAnchor.constraint(equalTo: listCard.leadingAnchor, constant: 12),
                s.trailingAnchor.constraint(equalTo: listCard.trailingAnchor, constant: -12),
                s.topAnchor.constraint(equalTo: listCard.topAnchor, constant: 6),
                s.bottomAnchor.constraint(equalTo: listCard.bottomAnchor, constant: -6)
            ])
            for occ in dayOccs {
                let row = makeTaskRow(task: occ.task, isDone: occ.isCompleted, occurrenceDate: occ.occurrenceDate)
                s.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: s.widthAnchor).isActive = true
            }
        }
    }

    // MARK: - Actions & Edit Sheet

    @objc private func viewModeChanged() {
        showCalendar = (viewSegmented.selectedSegment == 1)
        refresh()
    }

    @objc private func quickAddSubmit() {
        let title = quickTitleField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let tagIdx = quickTagPopup.indexOfSelectedItem
        let tagId = (tagIdx >= 0 && tagIdx < quickTagIds.count) ? quickTagIds[tagIdx] : PomodoroConstants.generalTagID
        let todayKey = PomodoroDate.todayDateKey()
        let dateKey: String?
        switch quickDatePopup.indexOfSelectedItem {
        case 0: dateKey = todayKey
        case 1: dateKey = PomodoroDate.addDays(toDateKey: todayKey, days: 1)
        case 2: dateKey = PomodoroDate.addDays(toDateKey: todayKey, days: 3)
        default: dateKey = nil
        }
        state.createTask(title: title, date: dateKey, tagId: tagId)
        quickTitleField.stringValue = ""
    }

    private func presentEditTaskSheet(_ task: PomodoroTask) {
        let alert = NSAlert()
        alert.messageText = "Aufgabe bearbeiten"
        alert.addButton(withTitle: "Sichern")
        alert.addButton(withTitle: "Abbrechen")
        alert.addButton(withTitle: "Löschen")

        let titleField = NSTextField(string: task.title)
        titleField.placeholderString = "Titel"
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
        titleField.widthAnchor.constraint(equalToConstant: 330).isActive = true
        dateField.widthAnchor.constraint(equalToConstant: 330).isActive = true
        tagPop.widthAnchor.constraint(equalToConstant: 330).isActive = true
        alert.accessoryView = form

        let handleResponse: (NSApplication.ModalResponse) -> Void = { [weak self] resp in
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

        if let win = window {
            alert.beginSheetModal(for: win, completionHandler: handleResponse)
        } else {
            handleResponse(alert.runModal())
        }
    }
}
