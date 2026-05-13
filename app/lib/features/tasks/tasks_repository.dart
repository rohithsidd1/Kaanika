import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';

/// The 5 fixed kanban columns. Stored as plain strings in `tasks.status`.
enum TaskStatus { backlog, todo, doing, review, done }

extension TaskStatusX on TaskStatus {
  String get db {
    return switch (this) {
      TaskStatus.backlog => 'backlog',
      TaskStatus.todo => 'todo',
      TaskStatus.doing => 'doing',
      TaskStatus.review => 'review',
      TaskStatus.done => 'done',
    };
  }

  String get label {
    return switch (this) {
      TaskStatus.backlog => 'Backlog',
      TaskStatus.todo => 'To do',
      TaskStatus.doing => 'In progress',
      TaskStatus.review => 'Review',
      TaskStatus.done => 'Done',
    };
  }

  static TaskStatus parse(String? s) {
    return switch (s) {
      'backlog' => TaskStatus.backlog,
      'doing' => TaskStatus.doing,
      'review' => TaskStatus.review,
      'done' => TaskStatus.done,
      _ => TaskStatus.todo,
    };
  }
}

enum TaskPriority { low, medium, high }

extension TaskPriorityX on TaskPriority {
  String get db => name;
  String get label => switch (this) {
        TaskPriority.low => 'Low',
        TaskPriority.medium => 'Medium',
        TaskPriority.high => 'High',
      };
  static TaskPriority parse(String? s) => switch (s) {
        'low' => TaskPriority.low,
        'high' => TaskPriority.high,
        _ => TaskPriority.medium,
      };
}

class Task {
  Task({
    required this.id,
    this.projectId,
    required this.title,
    this.description,
    required this.status,
    required this.priority,
    this.assigneeIds = const [],
    this.dueDate,
    this.tags = const [],
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? projectId;
  final String title;
  final String? description;
  final TaskStatus status;
  final TaskPriority priority;

  /// Multi-assignee — Notion-style. Empty list means unassigned.
  final List<String> assigneeIds;

  final DateTime? dueDate;
  final List<String> tags;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Back-compat shim: a few older widgets still treat tasks as single-assignee.
  /// They get the first assignee, or null when unassigned.
  String? get assigneeId =>
      assigneeIds.isEmpty ? null : assigneeIds.first;

  factory Task.fromJson(Map<String, dynamic> j) {
    final ids = (j['assignee_ids'] as List?)?.cast<String>() ?? const [];
    // Legacy fallback: rows that pre-date the assignee_ids column expose only
    // the singular `assignee_id`. Read it so old data still renders.
    final legacy = j['assignee_id'] as String?;
    final effective = ids.isNotEmpty
        ? ids
        : (legacy == null ? const <String>[] : [legacy]);
    return Task(
      id: j['id'] as String,
      projectId: j['project_id'] as String?,
      title: j['title'] as String,
      description: j['description'] as String?,
      status: TaskStatusX.parse(j['status'] as String?),
      priority: TaskPriorityX.parse(j['priority'] as String?),
      assigneeIds: effective,
      dueDate: j['due_date'] == null
          ? null
          : DateTime.parse(j['due_date'] as String),
      tags: ((j['tags'] as List?)?.cast<String>()) ?? const [],
      createdBy: j['created_by'] as String?,
      createdAt: DateTime.parse(j['created_at'] as String),
      updatedAt: DateTime.parse(j['updated_at'] as String),
    );
  }

  bool get isOverdue =>
      dueDate != null && status != TaskStatus.done && dueDate!.isBefore(DateTime.now());
}

class TasksRepository {
  final _client = SupabaseService.client;

  Stream<List<Task>> watchAll() {
    return _client
        .from('tasks')
        .stream(primaryKey: ['id'])
        .order('updated_at', ascending: false)
        .map((rows) => rows.map((r) => Task.fromJson(r)).toList());
  }

  Future<Task> create({
    required String title,
    String? description,
    String? projectId,
    List<String> assigneeIds = const [],
    TaskStatus status = TaskStatus.todo,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueDate,
    List<String> tags = const [],
  }) async {
    final user = SupabaseService.currentUser;
    final row = await _client.from('tasks').insert({
      'title': title,
      'description': description,
      'project_id': projectId,
      'assignee_ids': assigneeIds,
      // Keep the legacy single column in sync for any code still reading it.
      'assignee_id': assigneeIds.isEmpty ? null : assigneeIds.first,
      'status': status.db,
      'priority': priority.db,
      'due_date': dueDate?.toIso8601String().split('T').first,
      'tags': tags,
      'created_by': user?.id,
    }).select().single();
    return Task.fromJson(row);
  }

  Future<void> update(String id, Map<String, dynamic> patch) async {
    await _client.from('tasks').update(patch).eq('id', id);
  }

  Future<void> updateStatus(String id, TaskStatus status) async {
    await _client
        .from('tasks')
        .update({'status': status.db, 'updated_at': DateTime.now().toIso8601String()})
        .eq('id', id);
  }

  Future<void> delete(String id) async {
    await _client.from('tasks').delete().eq('id', id);
  }
}

final tasksRepoProvider = Provider((_) => TasksRepository());

final tasksStreamProvider = StreamProvider.autoDispose<List<Task>>((ref) {
  return ref.watch(tasksRepoProvider).watchAll();
});
