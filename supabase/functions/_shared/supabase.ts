import { createClient, SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

// Service-role client — bypasses RLS. Use only inside Edge Functions.
export function adminClient(): SupabaseClient {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } }
  );
}

// User-scoped client — respects RLS, uses the caller's JWT.
export function userClient(authHeader: string | null): SupabaseClient {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authHeader ?? "" } },
    }
  );
}
