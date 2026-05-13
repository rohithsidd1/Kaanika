#!/usr/bin/env bash
# Netlify build script — installs Flutter, then builds the web bundle.
# Netlify caches /opt/build/cache between builds, so subsequent runs skip
# the Flutter download.

set -euo pipefail

# ── Env vars (set in Netlify → Site settings → Environment) ──
: "${SUPABASE_URL:?SUPABASE_URL must be set in Netlify environment}"
: "${SUPABASE_ANON_KEY:?SUPABASE_ANON_KEY must be set in Netlify environment}"

FLUTTER_VERSION="${FLUTTER_VERSION:-3.24.0}"
FLUTTER_HOME="${NETLIFY_BUILD_BASE:-$HOME}/flutter"

# ── Install Flutter once, reuse from cache thereafter ──
if [ ! -d "$FLUTTER_HOME" ]; then
  echo "→ Downloading Flutter $FLUTTER_VERSION…"
  git clone --depth 1 -b "$FLUTTER_VERSION" \
    https://github.com/flutter/flutter.git "$FLUTTER_HOME"
else
  echo "→ Reusing cached Flutter at $FLUTTER_HOME"
fi
export PATH="$FLUTTER_HOME/bin:$PATH"

echo "→ flutter --version"
flutter --version

# Pre-warm dart + tooling (silent on subsequent runs).
flutter config --no-analytics >/dev/null

# ── Build ──
cd app
echo "→ flutter pub get"
flutter pub get

echo "→ flutter build web --release"
flutter build web --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"

echo "✅ Web build complete at app/build/web"
