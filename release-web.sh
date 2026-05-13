#!/usr/bin/env bash
# Kaanika — one-shot web production release to Netlify.
# Builds the Flutter web bundle with real env vars baked in, then ships it.
#
# Prereqs (one-time, you handle these once):
#   - .env at repo root with SUPABASE_URL and SUPABASE_ANON_KEY
#   - `netlify` CLI installed and logged in (`netlify login`)
#   - first run: the CLI asks "Create & configure a new site" → pick "kaanika"

set -e

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

if [ ! -f ".env" ]; then
  echo "ERROR: .env not found at $ROOT_DIR"
  exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

if [ -z "${SUPABASE_URL:-}" ] || [ -z "${SUPABASE_ANON_KEY:-}" ]; then
  echo "ERROR: SUPABASE_URL and SUPABASE_ANON_KEY required in .env"
  exit 1
fi

cd app

echo "→ Building Flutter web bundle (release, with env baked in)…"
flutter build web --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"

# SPA fallback: Flutter web uses client-side routing via go_router. Any path
# (/projects/123, /tasks, etc.) must serve index.html so the router can take
# over. Netlify reads this from `_redirects` in the publish dir.
echo "→ Writing SPA redirect for client-side routing…"
echo "/*  /index.html  200" > build/web/_redirects

echo "→ Shipping to Netlify (production)…"
# --dir: the folder to publish.
# --prod: production deploy, not a preview.
# First run prints a setup wizard; subsequent runs use the linked site.
netlify deploy --prod --dir=build/web

cd "$ROOT_DIR"
echo ""
echo "✅ Web release deployed."
echo ""
echo "If this is your FIRST deploy, two manual steps remain (one-time):"
echo "  1. Add the production URL to Supabase Auth → URL Configuration:"
echo "     https://supabase.com/dashboard/project/nykznxxnabghkehiqqkx/auth/url-configuration"
echo "     • Site URL  →  the netlify URL"
echo "     • Redirect URLs  →  add <netlify-url>/**"
echo ""
echo "  2. Add the production URL to Google OAuth Authorized JavaScript origins:"
echo "     https://console.cloud.google.com/apis/credentials"
