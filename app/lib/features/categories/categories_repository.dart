import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';
import 'category_model.dart';

class CategoriesRepository {
  final _client = SupabaseService.client;

  Future<List<Category>> list(CategoryScope scope) async {
    final rows = await _client
        .from('categories')
        .select()
        .eq('scope', scope.db)
        .order('name', ascending: true);
    return rows.map((r) => Category.fromJson(r)).toList();
  }

  Future<Category> create({
    required CategoryScope scope,
    required String name,
    String? color,
    String? icon,
    String? notes,
  }) async {
    final user = SupabaseService.currentUser;
    final row = await _client.from('categories').insert({
      'scope': scope.db,
      'name': name,
      'color': color,
      'icon': icon,
      'notes': notes,
      'created_by': user?.id,
    }).select().single();
    return Category.fromJson(row);
  }

  Future<void> update(String id, Map<String, dynamic> patch) async {
    await _client.from('categories').update(patch).eq('id', id);
  }

  Future<void> delete(String id) async {
    await _client.from('categories').delete().eq('id', id);
  }

  /// Live stream so the chips refresh across devices as people add categories.
  Stream<List<Category>> watch(CategoryScope scope) {
    return _client
        .from('categories')
        .stream(primaryKey: ['id'])
        .eq('scope', scope.db)
        .order('name', ascending: true)
        .map((rows) => rows.map((r) => Category.fromJson(r)).toList());
  }
}

final categoriesRepoProvider = Provider((_) => CategoriesRepository());

final categoriesStreamProvider = StreamProvider.autoDispose
    .family<List<Category>, CategoryScope>((ref, scope) {
  return ref.watch(categoriesRepoProvider).watch(scope);
});

/// Helper: look up a category by id without re-querying — uses the
/// already-cached list.
final categoryByIdProvider =
    Provider.autoDispose.family<Category?, String>((ref, id) {
  for (final scope in CategoryScope.values) {
    final list = ref.watch(categoriesStreamProvider(scope)).valueOrNull;
    if (list == null) continue;
    for (final c in list) {
      if (c.id == id) return c;
    }
  }
  return null;
});
