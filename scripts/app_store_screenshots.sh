#!/usr/bin/env bash
# App Store screenshots from demo mode on an iOS simulator (macOS only).
#
#   scripts/app_store_screenshots.sh [out_dir] [device]
#
# Builds the app in demo mode (sample data, meals logged to match),
# then launches it at each screen with a fixed time of day and a clean
# status bar, and saves 6.9-inch PNGs (1320x2868 on iPhone 17 Pro Max).
# Demo mode reads STEADY_SCREEN (routes, comma separated: the first is
# opened, the rest pushed) and STEADY_NOW (local start time) from the
# launch environment; see AppDependencies.fromEnvironment.
set -euo pipefail

OUT="${1:-build/app_store_screenshots}"
DEVICE="${2:-iPhone 17 Pro Max}"
BUNDLE_ID="io.github.aliaksandrkazarez.steady"
DAY="$(date +%Y-%m-%d)"
NOW="${STEADY_NOW:-${DAY}T18:40}"
WAIT="${WAIT:-20}"

# name|routes
SHOTS=(
  "01-home|/today"
  "02-insights|/insights"
  "03-week|/insights,/insights/week"
  "04-log-meal|/today,/log/new?kind=meal"
  "05-library|/settings,/settings/library"
  "06-read|/settings,/settings/library,/read/meal-spikes"
)

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

UDID="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if "iOS" not in runtime:
        continue
    for d in devices:
        if d["name"] == name:
            print(d["udid"])
' "$DEVICE" | tail -1)"
if [[ -z "$UDID" ]]; then
  echo "No available simulator named '$DEVICE'. Pick one from: xcrun simctl list devices available" >&2
  exit 1
fi

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl ui "$UDID" appearance "${APPEARANCE:-light}"
xcrun simctl status_bar "$UDID" override \
  --time "6:40" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

# Each shot is its own build: the screen and time are passed as
# --dart-define too, since some simulators hand the app an empty launch
# environment (SIMCTL_CHILD_* never arrives). About a minute per shot.
for shot in "${SHOTS[@]}"; do
  name="${shot%%|*}"
  routes="${shot#*|}"
  (cd "$ROOT/app" && flutter build ios --simulator --debug \
    --dart-define=STEADY_MODE=demo --dart-define=STEADY_VERSION=demo \
    --dart-define=STEADY_SCREEN="$routes" --dart-define=STEADY_NOW="$NOW")
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
  xcrun simctl install "$UDID" "$ROOT/app/build/ios/iphonesimulator/Runner.app"
  SIMCTL_CHILD_STEADY_SCREEN="$routes" SIMCTL_CHILD_STEADY_NOW="$NOW" \
    xcrun simctl launch "$UDID" "$BUNDLE_ID" >/dev/null
  sleep "$WAIT"
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$name.png" >/dev/null
  echo "$OUT/$name.png"
done

xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl status_bar "$UDID" clear
