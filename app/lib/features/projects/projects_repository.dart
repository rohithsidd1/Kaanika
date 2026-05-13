import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';
import 'project_model.dart';

class ProjectsRepository {
  final _table = SupabaseService.client.from('projects');

  Future<List<Project>> list() async {
    final rows = await _table.select().order('updated_at', ascending: false);
    return rows.map((r) => Project.fromJson(r)).toList();
  }

  Future<Project> getById(String id) async {
    final row = await _table.select().eq('id', id).single();
    return Project.fromJson(row);
  }

  Future<Project> create({
    required String name,
    String? description,
    String status = 'active',
    String priority = 'medium',
    DateTime? startDate,
    DateTime? endDate,
    num? clientAmount,
    num? materialCost,
  }) async {
    final user = SupabaseService.currentUser;
    final row = await _table.insert({
      'name': name,
      'description': description,
      'status': status,
      'priority': priority,
      'start_date': startDate?.toIso8601String().split('T').first,
      'end_date': endDate?.toIso8601String().split('T').first,
      'client_amount': clientAmount,
      'material_cost': materialCost,
      'created_by': user?.id,
    }).select().single();
    return Project.fromJson(row);
  }

  Future<void> update(String id, Map<String, dynamic> patch) async {
    await _table.update(patch).eq('id', id);
  }

  Future<void> delete(String id) async {
    await _table.delete().eq('id', id);
  }
}

final projectsRepoProvider = Provider((_) => ProjectsRepository());

final projectsListProvider = FutureProvider.autoDispose<List<Project>>((ref) {
  return ref.watch(projectsRepoProvider).list();
});

final projectByIdProvider =
    FutureProvider.autoDispose.family<Project, String>((ref, id) {
  return ref.watch(projectsRepoProvider).getById(id);
});
