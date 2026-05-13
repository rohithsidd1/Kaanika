# Rotate exposed keys before going live

During development we pasted these into chat — anyone with chat history could read them. Rotate now, before the production URL is shared.

After rotation, paste the **new** values into `.env`, then run `./deploy.sh` once so the Edge Functions pick up the new keys.

---

## 1. Supabase `service_role` key (high impact)

This key bypasses RLS — anyone with it has full DB access.

1. Open https://supabase.com/dashboard/project/nykznxxnabghkehiqqkx/settings/api
2. Scroll to **Project API keys** → next to `service_role`, click the **⋮ menu → Reset**
3. Confirm. Copy the new `service_role` key.
4. In `.env`, replace the value of `SUPABASE_SERVICE_ROLE_KEY`.

(The `anon` key in your `.env` is safe — it's already public-by-design.)

## 2. Groq API key

1. Open https://console.groq.com/keys
2. Find the existing key (the one starting `gsk_G2hF6uZgl…`) → click **Delete**
3. Click **Create API Key** → name it `kaanika-prod` → Copy
4. In `.env`, replace the value of `GROQ_API_KEY`.

## 3. Gemini API key

1. Open https://aistudio.google.com/apikey
2. Find the existing key (starts `AIzaSyCNtbi…`) → **Delete**
3. Click **Create API key** → Copy
4. In `.env`, replace the value of `GEMINI_API_KEY`.

## 4. Google OAuth client secret (optional, lower risk)

The secret was pasted but is only useful with the matching client ID. Safe to leave, but if you want to rotate:

1. Open https://console.cloud.google.com/apis/credentials
2. Click your OAuth 2.0 Client → **Reset secret**
3. In Supabase Auth → Providers → Google → paste the new secret.

(No `.env` change needed — Supabase stores this server-side.)

---

## 5. Push the rotated keys to production

After all the `.env` values are updated:

```bash
cd /Users/rohithsiddanathi/Desktop/pros/Kaanika
./deploy.sh
```

That re-deploys the Edge Functions with the new `GROQ_API_KEY` and `GEMINI_API_KEY` as Supabase Function secrets.

## 6. Verify

```bash
set -a && source .env && set +a
for fn in ai-generate-breakdown ai-search ai-summarize ai-rewrite-text; do
  curl -s -o /dev/null -w "$fn: HTTP %{http_code}\n" -X OPTIONS "$SUPABASE_URL/functions/v1/$fn"
done
```

All four should return `HTTP 200`. Then open the app — AI features should still work.
