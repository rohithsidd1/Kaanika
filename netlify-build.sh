#!/usr/bin/env bash
# Netlify build script — downloads Flutter's pre-built Linux SDK (the
# official way to run Flutter in CI), then builds the web bundle.
#
# We deliberately avoid `git clone` of the Flutter repo because Netlify's
# shallow clone of the build env leaves Flutter's internal git refs broken
# (origin/master missing), which causes `flutter --version` to crash.

set -euo pipefail

# ── Env vars (set in Netlify → Site settings → Environment) ──
: "${SUPABASE_URL:?SUPABASE_URL must be set in Netlify environment}"
: "${SUPABASE_ANON_KEY:?SUPABASE_ANON_KEY must be set in Netlify environment}"

FLUTTER_VERSION="${FLUTTER_VERSION:-3.29.0}"
FLUTTER_HOME="${NETLIFY_BUILD_BASE:-$HOME}/flutter"

# ── Install Flutter (pre-built tarball) ──
if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
  echo "→ Downloading Flutter $FLUTTER_VERSION pre-built SDK…"
  rm -rf "$FLUTTER_HOME"
  mkdir -p "$(dirname "$FLUTTER_HOME")"

  TARBALL="flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/${TARBALL}"

  curl -fsSL "$URL" -o "/tmp/${TARBALL}"
  tar -xJf "/tmp/${TARBALL}" -C "$(dirname "$FLUTTER_HOME")"
  rm "/tmp/${TARBALL}"
else
  echo "→ Reusing cached Flutter at $FLUTTER_HOME"
fi
export PATH="$FLUTTER_HOME/bin:$PATH"

echo "→ flutter --version"
flutter --version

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
