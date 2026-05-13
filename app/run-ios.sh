#!/usr/bin/env bash
# Launch Kaanika on the iOS Simulator (never on a physical / iCloud-paired iPhone).
set -e

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
if [ -f "$ROOT_DIR/.env" ]; then
  set -a; source "$ROOT_DIR/.env"; set +a
fi

if [ -z "$SUPABASE_URL" ] || [ -z "$SUPABASE_ANON_KEY" ]; then
  echo "SUPABASE_URL and SUPABASE_ANON_KEY must be set in .env"
  exit 1
fi

# ─── Pick a simulator: first booted one, else boot the newest iPhone available ───
DEVICE_ID=$(xcrun simctl list devices booted -j 2>/dev/null | python3 -c "
import json, sys
data = json.load(sys.stdin)
for runtime, devs in data['devices'].items():
    for d in devs:
        if d.get('state') == 'Booted' and 'iPhone' in d.get('name', ''):
            print(d['udid'])
            sys.exit(0)
" 2>/dev/null || true)

if [ -z "$DEVICE_ID" ]; then
  echo "No booted iPhone simulator — booting one now…"
  DEVICE_ID=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
# Find the newest iOS runtime that has an iPhone
best = None
for runtime, devs in data['devices'].items():
    if 'iOS' not in runtime:
        continue
    for d in devs:
        if 'iPhone' in d.get('name', '') and d.get('isAvailable', True):
            best = d['udid']
            break
    if best: break
print(best or '')
")
  if [ -z "$DEVICE_ID" ]; then
    echo "ERROR: No iPhone simulator available. Open Xcode → Settings → Platforms and install an iOS runtime."
    exit 1
  fi
  xcrun simctl boot "$DEVICE_ID"
fi

open -a Simulator
echo "Using simulator UDID: $DEVICE_ID"
sleep 2

flutter run -d "$DEVICE_ID" \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY" \
  "$@"
