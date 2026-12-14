part of '../main.dart';

extension _QuickCapture on _StudioState {
  Widget quickCapture() =>
      componentInteractions('quick-capture', quickCaptureBody());
  Widget quickCaptureBody() {
    final s = WorkbenchStrings.of(context);
    return Glass(
      componentId: 'quick-capture',
      p: p,
      radius: 18,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.edit_note_rounded, color: p.accent, size: 17),
                const SizedBox(width: 6),
                Text(
                  s.quickCaptureTitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.quickCaptureSubtitle,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: p.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: quickNote,
                    onSubmitted: (_) => saveQuickNote(),
                    style: TextStyle(fontSize: 12, color: p.ink),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: p.surface.withValues(
                        alpha: p.dark ? 0.25 : 0.45,
                      ),
                      hintText: l.mainQuickHint,
                      hintStyle: TextStyle(fontSize: 11, color: p.muted),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: l.mainCaptureIdea,
                  child: InkWell(
                    borderRadius: p.borderRadius(11),
                    onTap: saveQuickNote,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: p.borderRadius(11),
                        boxShadow: [
                          BoxShadow(
                            color: p.accent.withValues(
                              alpha: p.dark ? 0.30 : 0.24,
                            ),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        size: 17,
                        color: p.onAccent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> saveQuickNote() async {
    final text = quickNote.text.trim();
    if (text.isEmpty) return;
    if (widget.workbench != null) {
      final result = await pluginChange(
        PluginAction.create,
        Idea(
          text,
          '从一个小小的念头开始。',
          section == WorkbenchPage.projects
              ? '进行中'
              : section == WorkbenchPage.laboratory
              ? '实验'
              : '灵感',
          Icons.auto_awesome_outlined,
          const Color(0xFF9D87D4),
          favorite: section == WorkbenchPage.favorites,
        ),
      );
      if (result != null && mounted) {
        refreshPage(() {
          quickNote.clear();
          filter = GeneralFilter.all;
          query = '';
          search.clear();
        });
      }
      return;
    }
    refreshPage(() {
      ideas.insert(
        0,
        Idea(
          text,
          '从一个小小的念头开始。',
          section == WorkbenchPage.projects
              ? '进行中'
              : section == WorkbenchPage.laboratory
              ? '实验'
              : '灵感',
          Icons.auto_awesome_outlined,
          const Color(0xFF9D87D4),
          favorite: section == WorkbenchPage.favorites,
        ),
      );
      quickNote.clear();
      filter = GeneralFilter.all;
      query = '';
      search.clear();
    });
    persist();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l.mainIdeaSaved), duration: Duration(seconds: 2)),
    );
  }

  Widget scratchpad() => componentInteractions('daily', scratchpadBody());
  Widget scratchpadBody() {
    final items = dailyTipItems;
    final doneCount = items.where((item) => completed.contains(item.id)).length;
    final progress = items.isEmpty ? 0.0 : doneCount / items.length;
    return Glass(
      componentId: 'daily',
      p: p,
      radius: 20,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.bolt_outlined, color: p.accent, size: 17),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    l.mainDaily,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
                Text(
                  '$doneCount/${items.length}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: p.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: p.borderRadius(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: progress),
                duration: workbenchDuration(context, WorkbenchDurations.medium),
                curve: WorkbenchCurves.springOut,
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 4,
                  backgroundColor: p.line,
                  color: p.accent,
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final item in items)
              LittleTask(
                key: ValueKey('daily-task:${item.id}'),
                title: item.text,
                canChange: () =>
                    mounted &&
                    menuWritable &&
                    dailyTipItems.any((current) => current.id == item.id),
                done: completed.contains(item.id),
                onChanged: (done) => setDailyTipCompletion(item.id, done),
              ),
            const SizedBox(height: 8),
            Text(
              TipPreferencesScope.maybeOf(context)
                      ?.dailyCaption(l.mainSlowProgress) ??
                  l.mainSlowProgress,
              style: TextStyle(fontSize: 9, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}
