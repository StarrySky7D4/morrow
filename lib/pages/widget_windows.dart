part of '../main.dart';

extension _WidgetWindows on _StudioState {
  void _openFloatingWidget(String id) {
    final s = WorkbenchStrings.of(context);
    final existingIdx = _floatingWindows.indexWhere((w) => w.id == id);
    if (existingIdx >= 0) {
      _focusFloatingWidget(id);
      return;
    }
    final meta = switch (id) {
      'timer' => (s.timerTitle, Icons.timer_outlined, const Size(320, 290)),
      'schedule' => (
        s.scheduleTitle,
        Icons.calendar_month_rounded,
        const Size(340, 420),
      ),
      'countdown' => (
        s.countdownTitle,
        Icons.hourglass_bottom_rounded,
        const Size(320, 300),
      ),
      _ => (s.automationTitle, Icons.bolt_rounded, const Size(340, 340)),
    };
    final step = _floatingWindows.length * 28.0;
    refreshPage(() {
      _floatingWindows.add(
        FloatingWindowState(
          id: id,
          title: meta.$1,
          icon: meta.$2,
          offset: Offset(120 + step, 96 + step),
          size: meta.$3,
        ),
      );
    });
  }

  void _focusFloatingWidget(String id) {
    final idx = _floatingWindows.indexWhere((w) => w.id == id);
    if (idx < 0 || idx == _floatingWindows.length - 1) return;
    refreshPage(() {
      final item = _floatingWindows.removeAt(idx);
      _floatingWindows.add(item);
    });
  }

  void _moveFloatingWidget(String id, Offset delta) {
    final idx = _floatingWindows.indexWhere((w) => w.id == id);
    if (idx < 0) return;
    refreshPage(() {
      final cur = _floatingWindows[idx];
      _floatingWindows[idx] = cur.copyWith(offset: cur.offset + delta);
    });
  }

  void _resizeFloatingWidget(String id, Offset delta) {
    final idx = _floatingWindows.indexWhere((w) => w.id == id);
    if (idx < 0) return;
    refreshPage(() {
      final cur = _floatingWindows[idx];
      _floatingWindows[idx] = cur.copyWith(
        size: Size(
          (cur.size.width + delta.dx).clamp(
            FloatingWindowState.minWidth,
            FloatingWindowState.maxWidth,
          ),
          (cur.size.height + delta.dy).clamp(
            FloatingWindowState.minHeight,
            FloatingWindowState.maxHeight,
          ),
        ),
      );
    });
  }

  void _closeFloatingWidget(String id) {
    refreshPage(() {
      _floatingWindows.removeWhere((w) => w.id == id);
    });
  }

  void _handleFloatingDragEnd(String id, Size viewportSize) {
    final idx = _floatingWindows.indexWhere((w) => w.id == id);
    if (idx < 0 || !_detachedBridge.supportedPlatform) return;
    final cur = _floatingWindows[idx];
    const threshold = 36.0;
    final outside =
        cur.offset.dx < -threshold ||
        cur.offset.dy < -threshold ||
        cur.offset.dx + cur.size.width > viewportSize.width + threshold ||
        cur.offset.dy + cur.size.height > viewportSize.height + threshold;
    if (outside) {
      final relPos = cur.offset;
      _closeFloatingWidget(id);
      _detachNativeWidget(id, relPos: relPos);
    }
  }

  void _detachNativeWidget(String id, {Offset? relPos}) {
    if (!_detachedBridge.supportedPlatform) return;
    refreshPage(() {
      _detachedWidgetPinned[id] = _detachedWidgetPinned[id] ?? true;
      if (relPos != null) {
        _detachedWidgetRelPos[id] = relPos;
      }
    });
    _syncDetachedWindows();
  }

  void _handleDetachedAction(String id, String action) {
    if (!mounted) return;
    switch (action) {
      case 'toggle':
        _boundTimer?.toggle();
      case 'reset':
        _boundTimer?.reset();
      case 'togglePin':
        refreshPage(() {
          _detachedWidgetPinned[id] = !(_detachedWidgetPinned[id] ?? true);
        });
        _syncDetachedWindows();
      case 'dock':
        refreshPage(() {
          _detachedWidgetPinned.remove(id);
          _detachedWidgetRelPos.remove(id);
        });
        unawaited(_detachedBridge.close(id));
    }
  }

  DetachedWindowTheme _detachedTheme() {
    final surfaceColor = p.overridesMaterials
        ? p.surface
        : (p.backdrop == BackgroundMode.solid ? p.solidColor : p.surface);
    final radius = p.overridesMaterials ? p.uiTheme!.radius : p.cornerRadius;
    final family =
        Theme.of(context).textTheme.bodyMedium?.fontFamily ??
        'Microsoft YaHei UI';
    return DetachedWindowTheme(
      dark: p.dark,
      surfaceArgb: surfaceColor.toARGB32(),
      bgArgb: p.background.toARGB32(),
      inkArgb: p.ink.toARGB32(),
      mutedArgb: p.muted.toARGB32(),
      accentArgb: p.accent.toARGB32(),
      onAccentArgb: p.onAccent.toARGB32(),
      lineArgb: p.line.toARGB32(),
      edgeArgb: p.glassEdge.toARGB32(),
      cornerRadius: radius,
      frostedOpacity: p.frostedOpacity,
      isSolid: p.backdrop == BackgroundMode.solid,
      fontFamily: family,
    );
  }

  void _syncDetachedEditorsTheme() {
    if (!mounted || _detachedEditors.isEmpty) return;
    final theme = _detachedTheme();
    for (final entry in List<MapEntry<String, DetachedIdeaDraft>>.from(
      _detachedEditors.entries,
    )) {
      final draft = entry.value;
      final pinned = _detachedEditorPinned[draft.id] ?? true;
      unawaited(
        _detachedBridge.openEditor(
          id: draft.id,
          windowTitle: draft.isEdit ? l.mainEditIdeaTitle : l.mainNewIdeaTitle,
          title: draft.title,
          description: draft.description,
          category: draft.category,
          todos: draft.todos,
          pinned: pinned,
          dark: theme.dark,
          accentArgb: theme.accentArgb,
          bgArgb: theme.bgArgb,
          theme: theme,
          previewMode: draft.previewMode,
          updateThemeOnly: true,
        ),
      );
    }
  }

  void _syncDetachedWindows() {
    if (!mounted || _detachedWidgetPinned.isEmpty) return;
    final s = WorkbenchStrings.of(context);
    final now = DateTime.now();
    final theme = _detachedTheme();
    for (final entry in List<MapEntry<String, bool>>.from(
      _detachedWidgetPinned.entries,
    )) {
      final id = entry.key;
      final pinned = entry.value;
      final relPos = _detachedWidgetRelPos[id];
      if (id == 'timer' && _boundTimer != null) {
        final t = _boundTimer!;
        unawaited(
          _detachedBridge.openOrUpdate(
            id: 'timer',
            kind: 'timer',
            title: s.timerTitle,
            primaryText: t.formattedTime,
            secondaryText: t.linkedLabel ?? s.timerModeLabel(t.mode),
            badgeText: s.timerTodayStats(
              t.completedSessionsToday,
              t.focusMinutesToday,
            ),
            progress: t.progress,
            running: t.running,
            pinned: pinned,
            dark: theme.dark,
            accentArgb: theme.accentArgb,
            bgArgb: theme.bgArgb,
            theme: theme,
            relX: relPos?.dx.round(),
            relY: relPos?.dy.round(),
          ),
        );
      } else if (id == 'countdown' && _boundCountdown != null) {
        final item = _boundCountdown!.primaryForFooter(now);
        unawaited(
          _detachedBridge.openOrUpdate(
            id: 'countdown',
            kind: 'countdown',
            title: s.countdownTitle,
            primaryText: item == null
                ? s.countdownEmpty
                : s.countdownDaysBadge(item.daysFrom(now)),
            secondaryText: item?.title ?? '',
            badgeText: item?.targetDateKey ?? '',
            progress: 0.0,
            running: false,
            pinned: pinned,
            dark: theme.dark,
            accentArgb: theme.accentArgb,
            bgArgb: theme.bgArgb,
            theme: theme,
            relX: relPos?.dx.round(),
            relY: relPos?.dy.round(),
          ),
        );
      } else if (id == 'schedule' && _boundSchedule != null) {
        final todayItems = _boundSchedule!.entriesForDate(now);
        final first = todayItems.isEmpty ? null : todayItems.first;
        unawaited(
          _detachedBridge.openOrUpdate(
            id: 'schedule',
            kind: 'schedule',
            title: s.scheduleTitle,
            primaryText: first?.title ?? s.scheduleEmptyDay,
            secondaryText: first == null
                ? ''
                : (first.isAllDay ? s.scheduleAllDay : first.timeText),
            badgeText: s.scheduleTodayPending(
              _boundSchedule!.pendingCountForDate(now),
            ),
            progress: 0.0,
            running: false,
            pinned: pinned,
            dark: theme.dark,
            accentArgb: theme.accentArgb,
            bgArgb: theme.bgArgb,
            theme: theme,
            relX: relPos?.dx.round(),
            relY: relPos?.dy.round(),
          ),
        );
      } else if (id == 'automation' && _boundAutomation != null) {
        final enabled = _boundAutomation!.rules
            .where((r) => r.enabled)
            .toList();
        final latestLog = _boundAutomation!.logs.isEmpty
            ? null
            : _boundAutomation!.logs.first;
        unawaited(
          _detachedBridge.openOrUpdate(
            id: 'automation',
            kind: 'automation',
            title: s.automationTitle,
            primaryText: s.automationEnabledBadge(
              _boundAutomation!.enabledCount,
            ),
            secondaryText:
                latestLog?.summary ??
                (enabled.isNotEmpty ? enabled.first.name : ''),
            badgeText: enabled.isNotEmpty ? enabled.first.name : '',
            progress: 0.0,
            running: false,
            pinned: pinned,
            dark: theme.dark,
            accentArgb: theme.accentArgb,
            bgArgb: theme.bgArgb,
            theme: theme,
            relX: relPos?.dx.round(),
            relY: relPos?.dy.round(),
          ),
        );
      }
    }
  }

  Widget _buildDetachedNoticeCard(String id, String title, IconData icon) {
    final s = WorkbenchStrings.of(context);
    return Glass(
      componentId: id,
      p: p,
      radius: 20,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, size: 16, color: p.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.widgetDetachedBanner(title),
                style: TextStyle(fontSize: 11, color: p.ink),
              ),
            ),
            TextButton(
              onPressed: () => _handleDetachedAction(id, 'dock'),
              child: Text(
                s.widgetDockTooltip,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingWidgetContent(String id) => switch (id) {
    'timer' => timerWidget(embedded: true),
    'schedule' => scheduleWidget(embedded: true),
    'countdown' => countdownWidget(embedded: true),
    _ => automationWidget(embedded: true),
  };
}
