#!/bin/bash
# Takes the README screenshots in a fresh simulator and saves them to docs/screenshots.
# Needs network: it searches radio-browser.info and plays real streams (with sound).
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE_TYPE="${DEVICE_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro}"
# Newest installed iOS that supports the device.
RUNTIME="${RUNTIME:-$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
device = sys.argv[1]
runtimes = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]
            and any(t["identifier"] == device for t in r.get("supportedDeviceTypes", []))]
print(runtimes[-1]["identifier"])' "$DEVICE_TYPE")}"
OUT=docs/screenshots
RESULT=build/Screenshots.xcresult

UDID=$(xcrun simctl create "Walion Screenshots" "$DEVICE_TYPE" "$RUNTIME")
trap 'xcrun simctl shutdown "$UDID" 2>/dev/null; xcrun simctl delete "$UDID"' EXIT
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" >/dev/null
xcrun simctl ui "$UDID" appearance "${APPEARANCE:-light}"
xcrun simctl status_bar "$UDID" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100

rm -rf "$RESULT"
xcodebuild test -project Walion.xcodeproj -scheme Screenshots -destination "id=$UDID" \
  -derivedDataPath build -resultBundlePath "$RESULT" -quiet

rm -rf build/screenshot-attachments && mkdir -p build/screenshot-attachments "$OUT"
xcrun xcresulttool export attachments --path "$RESULT" --output-path build/screenshot-attachments
python3 - "$OUT" <<'PY'
import json, shutil, sys
out = sys.argv[1]
for test in json.load(open("build/screenshot-attachments/manifest.json")):
    for a in test["attachments"]:
        name = a["suggestedHumanReadableName"].split("_")[0]
        shutil.copy(f"build/screenshot-attachments/{a['exportedFileName']}", f"{out}/{name}.png")
        print(f"{out}/{name}.png")
PY
# 600 px wide: sharp in the README, small in git.
for f in "$OUT"/*.png; do sips --resampleWidth 600 "$f" >/dev/null; done
