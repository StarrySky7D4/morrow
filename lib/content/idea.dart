part of '../main.dart';

class Idea {
  Idea(
    this.title,
    this.description,
    this.category,
    this.icon,
    this.color, {
    this.favorite = false,
    this.time = '刚刚',
    this.todos = const [],
    String? id,
    Set<String>? completed,
    this.attachments = const [],
    String? stage,
    this.hypothesis = '',
    this.conclusion = '',
    this.contentRevision,
    this.contentOwner,
    this.versioned,
    this.contentDeleted = false,
    this.historicalReceipt = false,
  }) : id = id ?? nextId(),
       completed = completed ?? {},
       stage =
           stage ??
           (category == '进行中'
               ? '推进中'
               : category == '实验'
               ? '待验证'
               : '待整理');
  static int _sequence = 0;
  static String nextId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
  final String id;
  // Host-only snapshot metadata. These values are deliberately not persisted as local ideas.
  final Object? contentOwner;
  final VersionedIdeaView? versioned;
  final BigInt? contentRevision;
  final bool contentDeleted;
  final bool historicalReceipt;
  String title, description, category, stage, hypothesis, conclusion;
  final List<IdeaAttachment> attachments;
  final String time;
  final IconData icon;
  final Color color;
  final List<String> todos;
  bool favorite;
  final Set<String> completed;
  // V1 completion is a text membership relation, not a count of distinct labels.
  int get legacyCompletedCount => todos.where(completed.contains).length;
  bool get legacyAllComplete =>
      todos.isNotEmpty && todos.every(completed.contains);
  static const icons = [
    Icons.auto_awesome_outlined,
    Icons.spa_outlined,
    Icons.blur_on_rounded,
    Icons.widgets_outlined,
  ];
  Map<String, dynamic> toJson() {
    if (versioned != null) {
      throw StateError(
        'Versioned content cannot be serialized as a legacy idea',
      );
    }
    return {
      'id': id,
      'title': title,
      'description': description,
      'category': category,
      'time': time,
      'icon': icons.indexOf(icon),
      'color': color.toARGB32(),
      'favorite': favorite,
      'todos': todos,
      'completed': completed.toList(),
      'stage': stage,
      'hypothesis': hypothesis,
      'conclusion': conclusion,
      'attachments': attachments.map((a) => a.toJson()).toList(),
    };
  }

  factory Idea.fromJson(Map<String, dynamic> data) => Idea(
    data['title'] as String,
    data['description'] as String,
    data['category'] as String,
    icons[(data['icon'] as int).clamp(0, icons.length - 1)],
    Color(data['color'] as int),
    id: data['id'] as String,
    time: data['time'] as String,
    favorite: data['favorite'] as bool,
    todos: List<String>.from(data['todos'] as List),
    completed: Set<String>.from(data['completed'] as List),
    stage:
        data['stage'] as String? ??
        (data['category'] == '进行中'
            ? '推进中'
            : data['category'] == '实验'
            ? '待验证'
            : '待整理'),
    hypothesis: data['hypothesis'] as String? ?? '',
    conclusion: data['conclusion'] as String? ?? '',
    attachments: (data['attachments'] as List? ?? [])
        .map((a) => IdeaAttachment.fromJson(a as Map<String, dynamic>))
        .toList(),
  );
}
