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

  Future<Breakdown> create({
    required String projectId,
    required String name,
    int quantity = 1,
    num? pricePerPiece,
  }) async {
    final user = SupabaseService.currentUser;
    final row = await _client.from('breakdowns').insert({
      'project_id': projectId,
      'name': name,
      'quantity': quantity,
      'price_per_piece': pricePerPiece,
      'created_by': user?.id,
    }).select().single();
    return Breakdown.fromJson(row);
  }

  Future<Breakdown> get(String id) async {
    final row = await _client.from('breakdowns').select().eq('id', id).single();
    return Breakdown.fromJson(row);
  }

  /// Patch quantity, price_per_piece, name, etc. on a breakdown.
  Future<void> updateBreakdown(String id, Map<String, dynamic> patch) async {
    await _client.from('breakdowns').update(patch).eq('id', id);
  }

  /// Delete a breakdown. ON DELETE CASCADE in Postgres removes all child
  /// breakdown_nodes automatically.
  Future<void> deleteBreakdown(String id) async {
    await _client.from('breakdowns').delete().eq('id', id);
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
    num? valuePerPiece,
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
      'value_per_piece': valuePerPiece,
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

  /// Realtime stream of the breakdown row itself (so quantity/price changes
  /// from other devices sync live).
  Stream<Breakdown> watchBreakdown(String id) {
    return _client
        .from('breakdowns')
        .stream(primaryKey: ['id'])
        .eq('id', id)
        .map((rows) => rows.isEmpty
            ? throw StateError('Breakdown $id no longer exists')
            : Breakdown.fromJson(rows.first));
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

/// Live-updating breakdown row (used by the breakdown detail screen so
/// quantity / price edits from another device appear instantly).
final breakdownStreamProvider = StreamProvider.autoDispose
    .family<Breakdown, String>((ref, id) {
  return ref.watch(breakdownsRepoProvider).watchBreakdown(id);
});

final breakdownNodesStreamProvider = StreamProvider.autoDispose
    .family<List<BreakdownNode>, String>((ref, breakdownId) {
  return ref.watch(breakdownsRepoProvider).watchNodes(breakdownId);
});

/// Build a tree from flat node list. Pass [quantity] so per-piece leaves can
/// compute their total contribution (value_per_piece × quantity).
List<BreakdownTreeNode> buildTree(
  List<BreakdownNode> nodes, {
  int quantity = 1,
}) {
  final byParent = <String?, List<BreakdownNode>>{};
  for (final n in nodes) {
    byParent.putIfAbsent(n.parentId, () => []).add(n);
  }
  for (final list in byParent.values) {
    list.sort((a, b) => a.position.compareTo(b.position));
  }
  BreakdownTreeNode build(BreakdownNode n) => BreakdownTreeNode(
        node: n,
        quantity: quantity,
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

// ── Legacy section-based P&L (still useful for older AI-generated trees
// that put Revenue / Cost as top-level groups). The new per-piece economics
// path uses computeEconomics() in breakdown_models.dart instead.
enum SectionKind { revenue, cost, other }

SectionKind classifySection(String rawName) {
  final n = rawName.toLowerCase();
  if (n.contains('revenue') ||
      n.contains('income') ||
      n.contains('client pay') ||
      n.contains('sales')) {
    return SectionKind.revenue;
  }
  if (n.contains('cost') ||
      n.contains('expense') ||
      n.contains('expenditure') ||
      n.contains('material')) {
    return SectionKind.cost;
  }
  return SectionKind.other;
}

class PnLSummary {
  PnLSummary({this.revenue, this.cost});
  final num? revenue;
  final num? cost;

  num? get profit =>
      revenue == null || cost == null ? null : revenue! - cost!;
  double? get margin {
    final p = profit;
    if (p == null || revenue == null || revenue == 0) return null;
    return p / revenue!;
  }

  bool get hasAny => revenue != null || cost != null;
}

PnLSummary derivePnL(
    List<BreakdownTreeNode> roots, Map<String, num> totals) {
  num? revenue;
  num? cost;
  for (final t in roots) {
    if (t.node.type != NodeType.group) continue;
    final v = t.computeValue(totals);
    if (v == null) continue;
    switch (classifySection(t.node.name)) {
      case SectionKind.revenue:
        revenue = (revenue ?? 0) + v;
        break;
      case SectionKind.cost:
        cost = (cost ?? 0) + v;
        break;
      case SectionKind.other:
        break;
    }
  }
  return PnLSummary(revenue: revenue, cost: cost);
}

num? sumLeafValues(List<BreakdownTreeNode> roots) {
  num total = 0;
  var found = false;
  void walk(BreakdownTreeNode t) {
    if (t.node.type == NodeType.leaf) {
      if (t.node.valuePerPiece != null) {
        total += t.node.valuePerPiece! * t.quantity;
        found = true;
      } else if (t.node.value != null) {
        total += t.node.value!;
        found = true;
      }
    }
    for (final c in t.children) {
      walk(c);
    }
  }

  for (final r in roots) {
    walk(r);
  }
  return found ? total : null;
}
