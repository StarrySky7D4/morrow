part of '../main.dart';

@immutable
class DetachedIdeaDraft {
  const DetachedIdeaDraft({
    required this.id,
    required this.isEdit,
    this.previewMode = false,
    this.initialIdea,
    this.initialFavorite = false,
    this.title = '',
    this.description = '',
    this.category = '灵感',
    this.todos = '',
    this.stage = '待整理',
    this.hypothesis = '',
    this.conclusion = '',
  });

  final String id;
  final bool isEdit;
  final bool previewMode;
  final Idea? initialIdea;
  final bool initialFavorite;
  final String title;
  final String description;
  final String category;
  final String todos;
  final String stage;
  final String hypothesis;
  final String conclusion;

  DetachedIdeaDraft copyWith({
    String? title,
    String? description,
    String? category,
    String? todos,
    bool? previewMode,
  }) => DetachedIdeaDraft(
    id: id,
    isEdit: isEdit,
    previewMode: previewMode ?? this.previewMode,
    initialIdea: initialIdea,
    initialFavorite: initialFavorite,
    title: title ?? this.title,
    description: description ?? this.description,
    category: category ?? this.category,
    todos: todos ?? this.todos,
    stage: stage,
    hypothesis: hypothesis,
    conclusion: conclusion,
  );
}
