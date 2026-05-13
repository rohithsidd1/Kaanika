#!/usr/bin/env bash
# Build a release-signed Android APK ready for sideload distribution
# (WhatsApp / Drive / email). Uses Flutter's debug signing for simplicity
# — fine for an internal 4-user tool.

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

echo "→ Building APK (release, with env baked in)..."
flutter build apk --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"

APK=build/app/outputs/flutter-apk/app-release.apk
if [ ! -f "$APK" ]; then
  echo "ERROR: APK not found at $APK"
  exit 1
fi

SIZE=$(du -h "$APK" | cut -f1)
echo ""
echo "✅ Android APK built: $APK  ($SIZE)"
echo ""
echo "To install on a teammate's phone:"
echo "  1. Send them the APK (WhatsApp, Drive, email — anything)"
echo "  2. They tap it; Android prompts to allow 'install unknown apps' for that source"
echo "  3. Done. Login with Google works the same way."
