#!/usr/bin/env bash
# Kaanika — one-shot backend deploy.
# Run this AFTER `supabase login` (one-time interactive browser auth).
#
# What it does:
#   1. Links the local supabase/ folder to your project
#   2. Pushes the schema migration (creates all tables)
#   3. Deploys the 3 Edge Functions
#   4. Sets the Groq + Gemini secrets

set -e

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

if [ ! -f ".env" ]; then
  echo "ERROR: .env not found in $ROOT_DIR"
  exit 1
fi

# Load env
set -a
# shellcheck disable=SC1091
source .env
set +a

if [ -z "${SUPABASE_PROJECT_REF:-}" ]; then echo "ERROR: SUPABASE_PROJECT_REF not in .env"; exit 1; fi
if [ -z "${GROQ_API_KEY:-}" ];          then echo "ERROR: GROQ_API_KEY not in .env"; exit 1; fi
if [ -z "${GEMINI_API_KEY:-}" ];        then echo "ERROR: GEMINI_API_KEY not in .env"; exit 1; fi

cd supabase

echo "→ Linking to Supabase project $SUPABASE_PROJECT_REF…"
supabase link --project-ref "$SUPABASE_PROJECT_REF"

echo "→ Pushing database migrations…"
supabase db push

echo "→ Setting Edge Function secrets…"
supabase secrets set \
  GROQ_API_KEY="$GROQ_API_KEY" \
  GEMINI_API_KEY="$GEMINI_API_KEY" \
  --project-ref "$SUPABASE_PROJECT_REF"

echo "→ Deploying Edge Functions…"
supabase functions deploy ai-generate-breakdown --project-ref "$SUPABASE_PROJECT_REF"
supabase functions deploy ai-search             --project-ref "$SUPABASE_PROJECT_REF"
supabase functions deploy ai-summarize          --project-ref "$SUPABASE_PROJECT_REF"
supabase functions deploy ai-rewrite-text       --project-ref "$SUPABASE_PROJECT_REF"

cd "$ROOT_DIR"
echo ""
echo "✅ Backend deployed."
echo ""
echo "Next: from the app/ folder run ./run.sh to launch the app."
