import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase_client.dart';
import 'auth_providers.dart';

class MembersRepository {
  final _client = SupabaseService.client;

  Future<List<Member>> list() async {
    final rows = await _client
        .from('members')
        .select()
        .order('name', ascending: true);
    return rows.map((r) => Member.fromJson(r)).toList();
  }
}

final membersRepoProvider = Provider((_) => MembersRepository());

final allMembersProvider = FutureProvider<List<Member>>((ref) async {
  return ref.watch(membersRepoProvider).list();
});

/// Quick lookup: member by id (cached).
final memberByIdProvider =
    FutureProvider.family<Member?, String>((ref, id) async {
  final all = await ref.watch(allMembersProvider.future);
  return all.where((m) => m.id == id).cast<Member?>().firstOrNull;
});

extension _IterFirstOrNull<T> on Iterable<T?> {
  T? get firstOrNull => isEmpty ? null : first;
}
