part of '../main.dart';

extension _CardProjection on _StudioState {
  String categoryLabel(String value) => switch (value) {
    '灵感' => l.mainCategoryIdea,
    '进行中' => l.mainCategoryProject,
    '实验' => l.mainCategoryExperiment,
    _ => value,
  };
  String stageLabel(String value) {
    for (final stage in WorkbenchStage.values) {
      if (WorkbenchV1.stage(stage) == value) {
        return workbenchLabels.filter(StageFilter(stage));
      }
    }
    return value;
  }

  String timeLabel(String value) => switch (value) {
    '刚刚' => l.mainJustNow,
    '10 分钟前' => l.mainTenMinutesAgo,
    '1 小时前' => l.mainOneHourAgo,
    '3 小时前' => l.mainThreeHoursAgo,
    '昨天' => l.mainYesterday,
    _ => value,
  };
  String displayTitle(Idea idea) {
    final index = _sampleIndexes[idea.id];
    const originals = ['给灵感一个容器', '一个安静的数字花园', '周末，做点无用的东西', '我的桌面小助手'];
    if (index == null || idea.title != originals[index]) return idea.title;
    return [
      l.mainSampleTitle0,
      l.mainSampleTitle1,
      l.mainSampleTitle2,
      l.mainSampleTitle3,
    ][index];
  }

  String displayDescription(Idea idea) {
    final index = _sampleIndexes[idea.id];
    const originals = [
      '把突然冒出的念头放在这里。\n不急着完成，先让它发生。',
      '用小小的网页，收藏喜欢的文字、\n音乐和生活里的细枝末节。',
      '试试生成艺术，让代码长出\n意料之外的形状。',
      '一个低调常驻的伙伴，帮我记住\n那些容易忘记的小事。',
    ];
    if (index == null || idea.description != originals[index]) {
      return idea.description;
    }
    return [
      l.mainSampleBody0,
      l.mainSampleBody1,
      l.mainSampleBody2,
      l.mainSampleBody3,
    ][index];
  }

  String displayTodo(Idea idea, String todo) {
    if (!_sampleIndexes.containsKey(idea.id)) return todo;
    return switch (todo) {
      '整理第一批收藏' => l.mainSampleTodo0,
      '设计花园入口' => l.mainSampleTodo1,
      '种下一条新想法' => l.mainSampleTodo2,
      '画一个小小的原型' => l.mainSampleTodo3,
      '定义提醒交互' => l.mainSampleTodo4,
      _ => todo,
    };
  }

  bool get _usesHostQueries =>
      !widget.androidWorkbenchPreview && (widget.workbench?.writable ?? false);

  void pluginProjection() {
    if (widget.androidWorkbenchPreview) return;
    _queries.select(widget.workbench, (
      contentGeneration: _contentGeneration,
      section: section,
      filter: filter,
      text: query,
      sort: sort,
    ), deferred: _searchComposing);
  }

  List<Idea> _calculateVisibleIdeas() {
    pluginProjection();
    if (_usesHostQueries) {
      if (_queries.ids.isEmpty) return <Idea>[];
      final byId = {for (final idea in ideas) idea.id: idea};
      return [
        for (final id in _queries.ids)
          if (byId[id] != null) byId[id]!,
      ];
    }

    final conditions = (page: section, filter: filter, text: query, sort: sort);
    final cached = _localViews.remove(conditions);
    if (cached != null) {
      _localViews[conditions] = cached;
      return cached;
    }
    final needle = query.toLowerCase();
    final result = ideas.where((idea) {
      final sectionMatches = switch (section) {
        WorkbenchPage.inbox => idea.category == '灵感',
        WorkbenchPage.projects => idea.category == '进行中',
        WorkbenchPage.laboratory => idea.category == '实验',
        WorkbenchPage.favorites => idea.favorite,
        _ => true,
      };
      return sectionMatches &&
          matchesPageFilter(idea) &&
          (needle.isEmpty ||
              '${idea.title} ${idea.description} ${idea.hypothesis} ${idea.conclusion} ${idea.attachments.map((a) => a.source.name).join(' ')}'
                  .toLowerCase()
                  .contains(needle));
    }).toList();
    if (sort == WorkbenchSort.title) {
      result.sort((a, b) => a.title.compareTo(b.title));
    }
    if (sort == WorkbenchSort.favoritesFirst) {
      result.sort((a, b) => (b.favorite ? 1 : 0).compareTo(a.favorite ? 1 : 0));
    }
    const maxCachedCards = 20000;
    if (result.length > maxCachedCards) {
      // This newest view would evict every older view and then itself.
      _localViews.clear();
      return result;
    }
    _localViews[conditions] = List.unmodifiable(result);
    while (_localViews.length > 8 ||
        _localViews.values.fold<int>(0, (n, v) => n + v.length) >
            maxCachedCards) {
      _localViews.remove(_localViews.keys.first);
    }
    return result;
  }

  ({
    int inbox,
    int activeProjects,
    int totalProjects,
    int experiments,
    int favorites,
  })
  _computeFrameCounts() {
    final cached = _frameCounts;
    if (cached != null) return cached;
    var inbox = 0;
    var activeProjects = 0;
    var totalProjects = 0;
    var experiments = 0;
    var favorites = 0;
    for (final idea in ideas) {
      switch (idea.category) {
        case '灵感':
          inbox++;
        case '进行中':
          totalProjects++;
          if (projectStage(idea) != '已完成') activeProjects++;
        case '实验':
          experiments++;
      }
      if (idea.favorite) favorites++;
    }
    return _frameCounts = (
      inbox: inbox,
      activeProjects: activeProjects,
      totalProjects: totalProjects,
      experiments: experiments,
      favorites: favorites,
    );
  }

  int get _inboxCount => _computeFrameCounts().inbox;
  int get _activeProjectsCount => _computeFrameCounts().activeProjects;
  int get _experimentsCount => _computeFrameCounts().experiments;
  int get _favoritesCount => _computeFrameCounts().favorites;
  Map<WorkbenchPage, int> get _pageCounts {
    final counts = _computeFrameCounts();
    return {
      WorkbenchPage.overview: ideas.length,
      WorkbenchPage.inbox: counts.inbox,
      WorkbenchPage.projects: counts.totalProjects,
      WorkbenchPage.laboratory: counts.experiments,
      WorkbenchPage.favorites: counts.favorites,
    };
  }
}
