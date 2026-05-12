import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_client.dart';

final authStateChangesProvider = StreamProvider<AuthState>((ref) {
  return SupabaseService.auth.onAuthStateChange;
});

final currentSessionProvider = Provider<Session?>((ref) {
  ref.watch(authStateChangesProvider);
  return SupabaseService.auth.currentSession;
});

final currentUserProvider = Provider<User?>((ref) {
  ref.watch(authStateChangesProvider);
  return SupabaseService.currentUser;
});

final currentMemberProvider = FutureProvider<Member?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  final row = await SupabaseService.client
      .from('members')
      .select()
      .eq('id', user.id)
      .maybeSingle();
  if (row == null) return null;
  return Member.fromJson(row);
});

class Member {
  Member({
    required this.id,
    required this.email,
    this.name,
    this.avatarUrl,
  });

  final String id;
  final String email;
  final String? name;
  final String? avatarUrl;

  factory Member.fromJson(Map<String, dynamic> j) => Member(
        id: j['id'] as String,
        email: j['email'] as String,
        name: j['name'] as String?,
        avatarUrl: j['avatar_url'] as String?,
      );

  String get displayName => name ?? email.split('@').first;
}
