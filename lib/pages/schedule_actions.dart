part of '../main.dart';

extension _ScheduleActions on _StudioState {
  AutomationRuntime _automationRuntime() => AutomationRuntime(
    onPlayMusic: () {
      if (!music.playing && music.current != null && !music.blocked) {
        unawaited(music.toggle());
      }
    },
    onPauseMusic: () {
      if (music.playing) {
        unawaited(music.pause());
      }
    },
    onFooterReminder: (alert) => _footerReminders.post(alert),
    onEnterFocusMode: () {
      if (!focusMode && mounted) {
        refreshPage(() {
          focusMode = true;
          compactSettingsOpen = false;
        });
      }
    },
    onExitFocusMode: () {
      if (focusMode && mounted) {
        refreshPage(() => focusMode = false);
      }
    },
    onStartTimer: () => _boundTimer?.start(),
  );

  void _handleTimerStarted() {
    final auto = AutomationScope.of(context);
    if (auto == null || !mounted) return;
    auto.trigger(
      AutomationTrigger.timerStarted,
      runtime: _automationRuntime(),
      subject: _boundTimer?.linkedLabel,
      linkedCardId: _boundTimer?.linkedCardId,
    );
  }

  void _handleTimerCompleted() {
    final auto = AutomationScope.of(context);
    if (auto == null || !mounted) return;
    auto.trigger(
      AutomationTrigger.timerCompleted,
      runtime: _automationRuntime(),
      subject: _boundTimer?.linkedLabel,
      linkedCardId: _boundTimer?.linkedCardId,
    );
  }

  void _onScheduleOrCountdownChanged() {
    _checkDueSchedulesAndCountdowns();
    _syncDetachedWindows();
  }

  void _checkDueSchedulesAndCountdowns() {
    if (!mounted) return;
    final auto = AutomationScope.of(context);
    final schedule = _boundSchedule;
    final countdown = _boundCountdown;
    if (auto == null) return;
    final now = DateTime.now();
    if (schedule != null) {
      for (final entry in schedule.entriesForDate(now)) {
        if (entry.completed || entry.isAllDay) continue;
        final parts = entry.timeText.split(':');
        if (parts.length != 2) continue;
        final hh = int.tryParse(parts[0]);
        final mm = int.tryParse(parts[1]);
        if (hh == null || mm == null) continue;
        final due = DateTime(now.year, now.month, now.day, hh, mm);
        final diff = now.difference(due).inMinutes;
        final fireKey = '${entry.id}@${entry.dateKey}';
        if (diff >= 0 && diff <= 60 && _firedScheduleReminders.add(fireKey)) {
          auto.trigger(
            AutomationTrigger.scheduleDue,
            runtime: _automationRuntime(),
            subject: '${entry.timeText} ${entry.title}',
            scheduleDate: entry.date,
            linkedCardId: entry.linkedCardId,
            now: now,
          );
        }
      }
    }
    if (countdown != null) {
      for (final item in countdown.todayItems(now)) {
        final fireKey = '${item.id}@${item.targetDateKey}';
        if (_firedCountdownReminders.add(fireKey)) {
          auto.trigger(
            AutomationTrigger.countdownToday,
            runtime: _automationRuntime(),
            subject: item.title,
            linkedCardId: item.linkedCardId,
            now: now,
          );
        }
      }
    }
  }

  // Share a display snapshot across the inspector and floating widgets.
  // Timer ticks must not rebuild the whole workspace projection.
  List<ScheduleCardOption> _scheduleCardOptions() => _scheduleCards ??= [
    for (final idea in ideas)
      ScheduleCardOption(
        id: idea.id,
        title: displayTitle(idea),
        categoryLabel: categoryLabel(idea.category),
        icon: idea.icon,
        color: idea.color,
      ),
  ];

  void _focusScheduleDate(DateTime date) {
    final normalized = ScheduleEntry.dateOnly(date);
    final desktop = MediaQuery.sizeOf(context).width >= 1050;
    refreshPage(() {
      _selectedScheduleDate = normalized;
      codexFace = false;
      inspectorTab = InspectorTab.studio;
      if (desktop) {
        focusMode = false;
        showAppearance = true;
      } else {
        compactSettingsOpen = true;
      }
    });
    persist();
  }

  Future<void> _createOrEditSchedule({
    ScheduleEntry? entry,
    DateTime? date,
    String? linkedCardId,
    String? suggestedTitle,
  }) async {
    final prefs = SchedulePreferencesScope.of(context);
    if (prefs == null) return;
    final result = await showScheduleEntryDialog(
      context: context,
      palette: p,
      cards: _scheduleCardOptions(),
      initialDate: entry?.date ?? date ?? _selectedScheduleDate,
      initialEntry: entry,
      initialLinkedCardId: linkedCardId,
      initialTitle: suggestedTitle,
    );
    if (!mounted || result == null) return;
    if (entry == null) {
      await prefs.add(
        title: result.title,
        date: result.date,
        timeText: result.timeText,
        note: result.note,
        linkedCardId: result.linkedCardId,
      );
    } else {
      await prefs.update(result);
    }
    if (!mounted) return;
    refreshPage(() => _selectedScheduleDate = result.date);
  }

  void _openCardById(String cardId) {
    for (final idea in ideas) {
      if (idea.id == cardId) {
        openIdea(idea);
        return;
      }
    }
  }

  Future<void> _createOrEditCountdown({
    CountdownItem? item,
    String? linkedCardId,
  }) async {
    final prefs = CountdownScope.of(context);
    if (prefs == null) return;
    final result = await showCountdownDialog(
      context: context,
      palette: p,
      cards: _scheduleCardOptions(),
      initialItem: item,
      initialLinkedCardId: linkedCardId,
    );
    if (!mounted || result == null) return;
    if (item == null) {
      await prefs.add(
        title: result.title,
        targetDate: result.targetDate,
        note: result.note,
        pinned: result.pinned,
        linkedCardId: result.linkedCardId,
      );
    } else {
      await prefs.update(result);
    }
  }

  Future<void> _createAutomationRule() async {
    final auto = AutomationScope.of(context);
    if (auto == null) return;
    final result = await showAutomationRuleDialog(context: context, palette: p);
    if (!mounted || result == null) return;
    await auto.addRule(
      name: result.name,
      trigger: result.trigger,
      action: result.action,
      customMessage: result.customMessage,
    );
  }

  Widget timerWidget({bool embedded = false}) {
    final timer = TimerScope.of(context);
    if (timer == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    if (!embedded && _detachedWidgetPinned.containsKey('timer')) {
      return _buildDetachedNoticeCard(
        'timer',
        s.timerTitle,
        Icons.timer_outlined,
      );
    }
    final cards = _scheduleCardOptions();
    final card = ListenableBuilder(
      listenable: timer,
      builder: (context, _) => WorkbenchTimerCard(
        key: ValueKey((timer, widget.workbench, widget.libraryDirectory)),
        palette: p,
        controller: timer,
        cards: cards,
        embedded: embedded,
        onFloat: embedded ? null : () => _openFloatingWidget('timer'),
        onDetach: embedded || !_detachedBridge.supportedPlatform
            ? null
            : () => _detachNativeWidget('timer'),
      ),
    );
    return embedded ? card : componentInteractions('timer', card);
  }

  Widget countdownWidget({bool embedded = false}) {
    final prefs = CountdownScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    if (!embedded && _detachedWidgetPinned.containsKey('countdown')) {
      return _buildDetachedNoticeCard(
        'countdown',
        s.countdownTitle,
        Icons.hourglass_bottom_rounded,
      );
    }
    final cards = _scheduleCardOptions();
    final card = ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => WorkbenchCountdownCard(
        palette: p,
        preferences: prefs,
        cards: cards,
        embedded: embedded,
        onCreate: () => _createOrEditCountdown(),
        onEdit: (item) => _createOrEditCountdown(item: item),
        onOpenCard: _openCardById,
        onFloat: embedded ? null : () => _openFloatingWidget('countdown'),
        onDetach: embedded || !_detachedBridge.supportedPlatform
            ? null
            : () => _detachNativeWidget('countdown'),
      ),
    );
    return embedded ? card : componentInteractions('countdown', card);
  }

  Widget automationWidget({bool embedded = false}) {
    final prefs = AutomationScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    if (!embedded && _detachedWidgetPinned.containsKey('automation')) {
      return _buildDetachedNoticeCard(
        'automation',
        s.automationTitle,
        Icons.bolt_rounded,
      );
    }
    final card = ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => WorkbenchAutomationCard(
        palette: p,
        preferences: prefs,
        embedded: embedded,
        onCreateRule: _createAutomationRule,
        onRunRuleNow: (rule) =>
            prefs.runRuleNow(rule, runtime: _automationRuntime()),
        onFloat: embedded ? null : () => _openFloatingWidget('automation'),
        onDetach: embedded || !_detachedBridge.supportedPlatform
            ? null
            : () => _detachNativeWidget('automation'),
      ),
    );
    return embedded ? card : componentInteractions('automation', card);
  }

  Widget scheduleWidget({bool embedded = false}) {
    final prefs = SchedulePreferencesScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    if (!embedded && _detachedWidgetPinned.containsKey('schedule')) {
      return _buildDetachedNoticeCard(
        'schedule',
        s.scheduleTitle,
        Icons.calendar_month_rounded,
      );
    }
    final cards = _scheduleCardOptions();
    final card = ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => WorkbenchScheduleCard(
        palette: p,
        preferences: prefs,
        cards: cards,
        selectedDate: _selectedScheduleDate,
        embedded: embedded,
        onSelectDate: (date) => refreshPage(
          () => _selectedScheduleDate = ScheduleEntry.dateOnly(date),
        ),
        onOpenCard: _openCardById,
        onCreateEntry: () => _createOrEditSchedule(date: _selectedScheduleDate),
        onEditEntry: (entry) => _createOrEditSchedule(entry: entry),
        onFloat: embedded ? null : () => _openFloatingWidget('schedule'),
        onDetach: embedded || !_detachedBridge.supportedPlatform
            ? null
            : () => _detachNativeWidget('schedule'),
      ),
    );
    return embedded ? card : componentInteractions('schedule', card);
  }

  Widget _buildCardScheduleSection(Idea idea) {
    final prefs = SchedulePreferencesScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    final now = DateTime.now();
    return ListenableBuilder(
      listenable: prefs,
      builder: (_, _) {
        final items = prefs.entriesForCard(idea.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            Row(
              children: [
                Icon(Icons.event_note_rounded, size: 14, color: p.accent),
                const SizedBox(width: 6),
                Text(
                  s.scheduleCardSectionTitle,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  key: const ValueKey('idea-detail-add-schedule'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    splashFactory: NoSplash.splashFactory,
                  ),
                  onPressed: () => _createOrEditSchedule(
                    date: _selectedScheduleDate,
                    linkedCardId: idea.id,
                    suggestedTitle: displayTitle(idea),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: Text(
                    s.scheduleCardAdd,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (items.isEmpty)
              Text(
                s.scheduleCardEmpty,
                style: TextStyle(fontSize: 11, color: p.muted),
              )
            else
              for (final entry in items)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface.withValues(alpha: p.dark ? 0.25 : 0.45),
                    borderRadius: p.borderRadius(10),
                    border: Border.all(color: p.line),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        borderRadius: p.borderRadius(8),
                        onTap: () => prefs.toggleCompleted(entry.id),
                        child: Icon(
                          entry.completed
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 16,
                          color: entry.completed ? p.accent : p.muted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: entry.completed ? p.muted : p.ink,
                                decoration: entry.completed
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            Text(
                              s.formatScheduleStamp(entry, now),
                              style: TextStyle(fontSize: 10, color: p.accent),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: s.scheduleEdit,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _createOrEditSchedule(entry: entry),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 14,
                          color: p.muted,
                        ),
                      ),
                      IconButton(
                        tooltip: s.scheduleUnlinkTooltip,
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            prefs.update(entry.copyWith(clearLinkedCard: true)),
                        icon: Icon(
                          Icons.link_off_rounded,
                          size: 14,
                          color: p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        );
      },
    );
  }
}
