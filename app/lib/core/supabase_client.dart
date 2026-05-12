import 'package:supabase_flutter/supabase_flutter.dart';
import 'env.dart';

class SupabaseService {
  static Future<void> init() async {
    if (!Env.isConfigured) {
      throw StateError(
        'Supabase env vars missing. Run with --dart-define=SUPABASE_URL=... and SUPABASE_ANON_KEY=...',
      );
    }
    await Supabase.initialize(
      url: Env.supabaseUrl,
      anonKey: Env.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
      realtimeClientOptions: const RealtimeClientOptions(
        eventsPerSecond: 10,
      ),
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
  static GoTrueClient get auth => Supabase.instance.client.auth;
  static User? get currentUser => Supabase.instance.client.auth.currentUser;
}
