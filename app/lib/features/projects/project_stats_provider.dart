import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';

/// Aggregated economics + activity for a single project.
/// Revenue and cost are derived from the project's breakdowns when present;
/// otherwise they fall back to the manually-entered project fields.
class ProjectStats {
  ProjectStats({
    required this.projectId,
    this.revenue = 0,
    this.totalCost = 0,
    this.breakdownCount = 0,
    this.totalTasks = 0,
    this.doneTasks = 0,
    this.memberIds = const [],
  });

  final String projectId;
  final num revenue;
  final num totalCost;
  final int breakdownCount;
  final int totalTasks;
  final int doneTasks;
  final List<String> memberIds;

  /// Back-compat alias used by some older widgets — same as [revenue].
  num get totalValue => revenue;

  num get profit => revenue - totalCost;

  /// profit / revenue. Null if revenue == 0 (margin meaningless).
  double? get margin => revenue == 0 ? null : profit / revenue;

  double get taskProgress => totalTasks == 0 ? 0 : doneTasks / totalTasks;

  /// True if this project's economics come from at least one breakdown.
  bool get fromBreakdowns => breakdownCount > 0;

  factory ProjectStats.fromJson(Map<String, dynamic> j) => ProjectStats(
        projectId: j['project_id'] as String,
        revenue:
            (j['revenue'] as num?) ?? (j['total_value'] as num?) ?? 0,
        totalCost: (j['total_cost'] as num?) ?? 0,
        breakdownCount: (j['breakdown_count'] as num?)?.toInt() ?? 0,
        totalTasks: (j['total_tasks'] as num?)?.toInt() ?? 0,
        doneTasks: (j['done_tasks'] as num?)?.toInt() ?? 0,
        memberIds:
            ((j['member_ids'] as List?)?.cast<String>()) ?? const [],
      );
}

/// Aggregated economics across ALL projects (used in the projects list
/// portfolio header).
class WorkspaceStats {
  WorkspaceStats({
    this.totalProjects = 0,
    this.activeProjects = 0,
    this.completedProjects = 0,
    this.revenue = 0,
    this.totalCost = 0,
    this.totalTasks = 0,
    this.doneTasks = 0,
  });
  final int totalProjects;
  final int activeProjects;
  final int completedProjects;
  final num revenue;
  final num totalCost;
  final int totalTasks;
  final int doneTasks;

  num get profit => revenue - totalCost;
  double? get margin => revenue == 0 ? null : profit / revenue;
  bool get hasFinancials => revenue != 0 || totalCost != 0;
}

/// One-shot RPC that returns a row per project with aggregated stats.
/// Falls back to an empty map on error so the UI degrades gracefully.
final projectSummariesProvider =
    FutureProvider.autoDispose<Map<String, ProjectStats>>((ref) async {
  try {
    final rows = await SupabaseService.client.rpc('project_summaries');
    if (rows is! List) return {};
    final list = rows.cast<Map<String, dynamic>>();
    return {
      for (final r in list) r['project_id'] as String: ProjectStats.fromJson(r)
    };
  } catch (_) {
    return {};
  }
});

/// Stats for a single project (derived from the map above).
final projectStatsProvider =
    Provider.autoDispose.family<ProjectStats, String>((ref, id) {
  final map = ref.watch(projectSummariesProvider).valueOrNull ?? const {};
  return map[id] ?? ProjectStats(projectId: id);
});
