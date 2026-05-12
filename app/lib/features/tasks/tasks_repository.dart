import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';

class Task {
  Task({
    required this.id,
    this.projectId,
    required this.title,
    this.description,
    required this.status,
    required this.priority,
    this.assigneeId,
    this.dueDate,
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? projectId;
  final String title;
  final String? description;
  final String status; // todo | doing | done
  final String priority;
  final String? assigneeId;
  final DateTime? dueDate;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as String,
        projectId: j['project_id'] as String?,
        title: j['title'] as String,
        description: j['description'] as String?,
        status: j['status'] as String? ?? 'todo',
        priority: j['priority'] as String? ?? 'medium',
        assigneeId: j['assignee_id'] as String?,
        dueDate: j['due_date'] == null
            ? null
            : DateTime.parse(j['due_date'] as String),
        createdBy: j['created_by'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
      );
}

class TasksRepository {
  final _client = SupabaseService.client;

  Stream<List<Task>> watchAll() {
    return _client
        .from('tasks')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((rows) => rows.map((r) => Task.fromJson(r)).toList());
  }

  Future<Task> create({
    required String title,
    String? description,
    String? projectId,
    String? assigneeId,
    String status = 'todo',
    String priority = 'medium',
    DateTime? dueDate,
  }) async {
    final user = SupabaseService.currentUser;
    final row = await _client.from('tasks').insert({
      'title': title,
      'description': description,
      'project_id': projectId,
      'assignee_id': assigneeId,
      'status': status,
      'priority': priority,
      'due_date': dueDate?.toIso8601String().split('T').first,
      'created_by': user?.id,
    }).select().single();
    return Task.fromJson(row);
  }

  Future<void> update(String id, Map<String, dynamic> patch) async {
    await _client.from('tasks').update(patch).eq('id', id);
  }

  Future<void> delete(String id) async {
    await _client.from('tasks').delete().eq('id', id);
  }
}

final tasksRepoProvider = Provider((_) => TasksRepository());

final tasksStreamProvider = StreamProvider.autoDispose<List<Task>>((ref) {
  return ref.watch(tasksRepoProvider).watchAll();
});
