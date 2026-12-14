part of '../main.dart';

extension _CardViewport on _StudioState {
  Widget _heroBackdropArtwork() {
    final plugin = ThemePluginScope.of(context)?.plugin;
    if (p.uiTheme != null && plugin != null) {
      return ThemeArtwork(plugin: plugin);
    }
    if (p.uiEffect?.enableHeroOrb == false) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(child: CustomPaint(painter: OrbPainter(p)));
  }

  Widget workspaceViewport({required bool desktop, required bool sidebar}) {
    final layout =
        LayoutPluginScope.of(context)?.effectiveLayout ??
        UiLayoutSpec.defaultPreset;
    final items = visibleIdeas;
    final queryPending =
        _usesHostQueries &&
        _queries.phase == QueryPhase.loading &&
        !_queries.refreshing;
    final showInlineCapture = !desktop || !showAppearance || focusMode;
    return WorkspaceViewport(
      page: section.id,
      pageIndex: section.index,
      session: widget.workbench ?? this,
      queryPending: queryPending,
      compactList: compactCards,
      maxColumns: layout.maxGridColumns,
      cardGap: layout.cardGap,
      contentMaxWidth: layout.contentMaxWidth,
      ecoMode: p.ecoMode,
      cardRegionKey: ValueKey(switch (section) {
        WorkbenchPage.inbox => 'inbox-list',
        WorkbenchPage.projects => 'project-board',
        WorkbenchPage.laboratory => 'experiment-journal',
        WorkbenchPage.favorites => 'favorites-library',
        _ => 'overview-cards',
      }),
      ids: [for (final idea in items) idea.id],
      twoColumnWidth: switch (section) {
        WorkbenchPage.overview => 460,
        WorkbenchPage.projects => 660,
        _ => double.infinity,
      },
      threeColumnWidth: section == WorkbenchPage.overview
          ? 860
          : double.infinity,
      status: cardsStatus(items),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (section == WorkbenchPage.overview) ...[
            if (layout.showHero)
              WorkbenchBentoHero(
                palette: p,
                backdropArtwork: _heroBackdropArtwork(),
                inboxCount: _inboxCount,
                activeProjectsCount: _activeProjectsCount,
                experimentsCount: _experimentsCount,
                favoritesCount: _favoritesCount,
                headerStyle: layout.headerStyle,
                onSelectPage: selectSection,
                onCreateIdea: createIdea,
                wrapInteractions: componentInteractions,
              ),
          ] else
            pageIntro(),
          if (section != WorkbenchPage.overview || layout.showHero)
            const SizedBox(height: 18),
          WorkspaceFilterBar(
            palette: p,
            section: section,
            filter: filter,
            pageFilters: pageFilters,
            query: query,
            visibleCount: items.length,
            queryPending: queryPending,
            sortMenu: cardSortMenu(),
            onSelectFilter: (label) => refreshPage(() => filter = label),
            onClearQuery: () => refreshPage(() {
              search.clear();
              query = '';
            }),
          ),
          const SizedBox(height: 14),
        ],
      ),
      itemBuilder: (_, index) => sortableCard(
        items[index],
        section == WorkbenchPage.overview
            ? ideaCard(items[index])
            : specializedCard(items[index], index),
      ),
      footer: Padding(
        padding: EdgeInsets.only(
          top: showInlineCapture ? 20 : 0,
          bottom: sidebar
              ? (layout.showFooterOverlay ? 76 : 24)
              : (layout.showFooterOverlay ? 136 : 96),
        ),
        child: showInlineCapture ? quickCapture() : const SizedBox.shrink(),
      ),
    );
  }

  Widget? cardsStatus(List<Idea> items) {
    if (_usesHostQueries &&
        _queries.phase != QueryPhase.ready &&
        !_queries.refreshing) {
      final failed = _queries.phase == QueryPhase.failed;
      final capacity = failed && (_queries.failure?.capacity ?? false);
      return Glass(
        componentId: 'query-status',
        p: p,
        child: SizedBox(
          height: 160,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!failed)
                  SizedBox(
                    width: 100,
                    child: LinearProgressIndicator(color: p.accent),
                  ),
                const SizedBox(height: 12),
                Text(
                  failed
                      ? capacity
                            ? l.mainQueryCapacity
                            : (_queries.failure?.terminal ?? false)
                            ? l.mainQueryTerminated
                            : l.mainQueryUnknown
                      : l.mainQueryLoading,
                  key: ValueKey(failed ? 'query-error' : 'query-loading'),
                  style: TextStyle(color: p.muted),
                ),
                if (capacity)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Text(
                      l.mainQueryCapacityDetail,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ),
                if (failed)
                  TextButton(
                    key: const ValueKey('query-retry'),
                    onPressed: _queries.retry,
                    child: Text(
                      capacity
                          ? l.mainCheckAgain
                          : (_queries.failure?.terminal ?? false)
                          ? l.mainQueryAgain
                          : l.mainQueryRetry,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return Glass(
        componentId: 'empty',
        p: p,
        child: SizedBox(
          height: 160,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.search_off_rounded, color: p.muted),
                const SizedBox(height: 12),
                Text(l.mainNoMatches, style: TextStyle(color: p.muted)),
                TextButton(
                  onPressed: () => refreshPage(() {
                    search.clear();
                    query = '';
                    filter = GeneralFilter.all;
                    section = WorkbenchPage.overview;
                  }),
                  child: Text(l.mainViewAll),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return null;
  }

  Widget ideaCard(Idea idea) {
    void toggleFavorite() {
      if (widget.workbench != null) {
        pluginChange(PluginAction.favorite, idea, flag: !idea.favorite);
        return;
      }
      refreshPage(() => idea.favorite = !idea.favorite);
      persist();
    }

    final totalSteps = idea.versioned?.tasks.length ?? idea.todos.length;
    final completedSteps =
        idea.versioned?.completeCount ?? idea.legacyCompletedCount;
    final ambiguousSteps = idea.versioned?.ambiguousCount ?? 0;
    final favoriteTooltip = idea.favorite
        ? l.mainUnfavoriteTooltip(displayTitle(idea))
        : l.mainFavoriteTooltip(displayTitle(idea));
    final attachmentHintLabel = idea.attachments.isNotEmpty
        ? l.mainCardAttachments(
            idea.attachments.length,
            idea.attachments.first.source.name,
          )
        : null;
    final schedulePrefs = SchedulePreferencesScope.of(context);
    final cardSchedules =
        schedulePrefs?.entriesForCard(idea.id) ?? const <ScheduleEntry>[];
    final primarySchedule = schedulePrefs?.primaryEntryForCard(idea.id);
    final s = WorkbenchStrings.of(context);
    final scheduleLabel = primarySchedule == null
        ? null
        : s.formatCardScheduleBadge(
            primarySchedule,
            DateTime.now(),
            cardSchedules.length,
          );
    final scheduleCompleted = primarySchedule?.completed ?? false;
    final onTapSchedule = primarySchedule == null
        ? null
        : () => _focusScheduleDate(primarySchedule.date);

    return cardInteractions(
      idea,
      radius: compactCards ? 16 : 20,
      compactCards
          ? WorkbenchIdeaListRow(
              palette: p,
              id: idea.id,
              title: displayTitle(idea),
              description: displayDescription(idea),
              categoryLabel: categoryLabel(idea.category),
              timeLabel: timeLabel(idea.time),
              icon: idea.icon,
              color: idea.color,
              favorite: idea.favorite,
              favoriteTooltip: favoriteTooltip,
              attachmentCount: idea.attachments.length,
              scheduleLabel: scheduleLabel,
              scheduleCompleted: scheduleCompleted,
              onTapSchedule: onTapSchedule,
              completedSteps: completedSteps,
              totalSteps: totalSteps,
              onTap: () => openIdea(idea),
              onToggleFavorite: toggleFavorite,
            )
          : WorkbenchIdeaCard(
              palette: p,
              id: idea.id,
              title: displayTitle(idea),
              description: displayDescription(idea),
              categoryLabel: categoryLabel(idea.category),
              timeLabel: timeLabel(idea.time),
              icon: idea.icon,
              color: idea.color,
              favorite: idea.favorite,
              favoriteTooltip: favoriteTooltip,
              attachmentCount: idea.attachments.length,
              attachmentHintLabel: attachmentHintLabel,
              scheduleLabel: scheduleLabel,
              scheduleCompleted: scheduleCompleted,
              onTapSchedule: onTapSchedule,
              completedSteps: completedSteps,
              totalSteps: totalSteps,
              ambiguousSteps: ambiguousSteps,
              canEdit: canChangeCard(idea),
              density:
                  (LayoutPluginScope.of(context)?.effectiveLayout ??
                          UiLayoutSpec.defaultPreset)
                      .cardDensity,
              onTap: () => openIdea(idea),
              onToggleFavorite: toggleFavorite,
              onEdit: () => openIdea(idea, initialAction: 'edit'),
            ),
    );
  }
}
