import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';
import 'breakdown_models.dart';

class BreakdownsRepository {
  final _client = SupabaseService.client;

  Future<List<Breakdown>> forProject(String projectId) async {
    final rows = await _client
        .from('breakdowns')
        .select()
        .eq('project_id', projectId)
        .order('updated_at', ascending: false);
    return rows.map((r) => Breakdown.fromJson(r)).toList();
  }

  Future<Breakdown> create({required String projectId, required String name}) async {
    final user = SupabaseService.currentUser;
    final row = await _client.from('breakdowns').insert({
      'project_id': projectId,
      'name': name,
      'created_by': user?.id,
    }).select().single();
    return Breakdown.fromJson(row);
  }

  Future<Breakdown> get(String id) async {
    final row = await _client.from('breakdowns').select().eq('id', id).single();
    return Breakdown.fromJson(row);
  }

  Future<List<BreakdownNode>> listNodes(String breakdownId) async {
    final rows = await _client
        .from('breakdown_nodes')
        .select()
        .eq('breakdown_id', breakdownId)
        .order('position');
    return rows.map((r) => BreakdownNode.fromJson(r)).toList();
  }

  Future<BreakdownNode> insertNode({
    required String breakdownId,
    String? parentId,
    required String name,
    num? value,
    String? formula,
    NodeType type = NodeType.leaf,
    int position = 0,
  }) async {
    final user = SupabaseService.currentUser;
    final row = await _client.from('breakdown_nodes').insert({
      'breakdown_id': breakdownId,
      'parent_id': parentId,
      'name': name,
      'value': value,
      'formula': formula,
      'node_type': switch (type) {
        NodeType.group => 'group',
        NodeType.formula => 'formula',
        NodeType.leaf => 'leaf',
      },
      'position': position,
      'updated_by': user?.id,
    }).select().single();
    return BreakdownNode.fromJson(row);
  }

  Future<void> updateNode(String id, Map<String, dynamic> patch) async {
    final user = SupabaseService.currentUser;
    await _client
        .from('breakdown_nodes')
        .update({...patch, 'updated_by': user?.id})
        .eq('id', id);
  }

  Future<void> deleteNode(String id) async {
    await _client.from('breakdown_nodes').delete().eq('id', id);
  }

  /// Realtime stream of node changes for one breakdown.
  Stream<List<BreakdownNode>> watchNodes(String breakdownId) {
    return _client
        .from('breakdown_nodes')
        .stream(primaryKey: ['id'])
        .eq('breakdown_id', breakdownId)
        .order('position')
        .map((rows) => rows.map((r) => BreakdownNode.fromJson(r)).toList());
  }
}

final breakdownsRepoProvider = Provider((_) => BreakdownsRepository());

final breakdownsForProjectProvider = FutureProvider.autoDispose
    .family<List<Breakdown>, String>((ref, projectId) {
  return ref.watch(breakdownsRepoProvider).forProject(projectId);
});

final breakdownProvider =
    FutureProvider.autoDispose.family<Breakdown, String>((ref, id) {
  return ref.watch(breakdownsRepoProvider).get(id);
});

final breakdownNodesStreamProvider = StreamProvider.autoDispose
    .family<List<BreakdownNode>, String>((ref, breakdownId) {
  return ref.watch(breakdownsRepoProvider).watchNodes(breakdownId);
});

/// Build a tree from flat node list.
List<BreakdownTreeNode> buildTree(List<BreakdownNode> nodes) {
  final byParent = <String?, List<BreakdownNode>>{};
  for (final n in nodes) {
    byParent.putIfAbsent(n.parentId, () => []).add(n);
  }
  for (final list in byParent.values) {
    list.sort((a, b) => a.position.compareTo(b.position));
  }
  BreakdownTreeNode build(BreakdownNode n) => BreakdownTreeNode(
        node: n,
        children: (byParent[n.id] ?? []).map(build).toList(),
      );
  return (byParent[null] ?? []).map(build).toList();
}

/// Walk the tree to compute named totals (for formula evaluation).
Map<String, num> computeNamedTotals(List<BreakdownTreeNode> roots) {
  final result = <String, num>{};
  void walk(BreakdownTreeNode t) {
    for (final c in t.children) {
      walk(c);
    }
    final v = t.computeValue(result);
    if (v != null) result[t.node.name] = v;
  }
  for (final r in roots) {
    walk(r);
  }
  return result;
}
