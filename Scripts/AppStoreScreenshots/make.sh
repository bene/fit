#!/bin/zsh
#
#  Builds the app, captures demo-data screens on an iPhone 6.9" simulator,
#  and composes the App Store screenshots into AppStore/Screenshots.
#
#  Usage (from the repo root):  Scripts/AppStoreScreenshots/make.sh [simulator-udid]
#  Set RAW=<dir> to keep the raw captures there (handy for adjusting callout crops).
#
set -euo pipefail

ROOT=${0:A:h:h:h}
WORK=$(mktemp -d)
OUT="$ROOT/AppStore/Screenshots"
BID=dev.bene.fit
# Any 6.9" iPhone (Pro Max) renders at 1320 × 2868, the size App Store Connect asks for.
SIM=${1:-$(xcrun simctl list devices available | grep -E "iPhone 1[6-9] Pro Max" | tail -1 | grep -oE "[0-9A-F-]{36}")}

echo "› Simulator $SIM"
xcrun simctl boot "$SIM" 2>/dev/null || true
# US formats (77.5 kg, 9:41 AM), light mode, clean status bar.
xcrun simctl spawn "$SIM" defaults write -g AppleLocale en_US
xcrun simctl spawn "$SIM" defaults write -g AppleLanguages -array en
xcrun simctl shutdown "$SIM"; xcrun simctl boot "$SIM"; sleep 8
xcrun simctl ui "$SIM" appearance light
xcrun simctl status_bar "$SIM" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100

echo "› Building"
xcodebuild -project "$ROOT/fit.xcodeproj" -scheme fit -configuration Debug -destination "id=$SIM" \
  -derivedDataPath "$WORK/dd" build -quiet
xcrun simctl install "$SIM" "$(find "$WORK/dd/Build/Products" -maxdepth 2 -name fit.app | head -1)"

echo "› Capturing"
RAW=${RAW:-$WORK/raw}
mkdir -p "$RAW"
for screen in log progress detail workout history library today; do
  xcrun simctl terminate "$SIM" $BID 2>/dev/null || true
  # Progress at 4 weeks: the demo history is 12 weeks long, so longer ranges have nothing to compare with.
  xcrun simctl launch "$SIM" $BID -demo -screen $screen -progressRange weeks4 >/dev/null
  sleep 8
  # The demo's live workout started 26 minutes ago in real time: show the real clock on Today.
  [[ $screen == today ]] && xcrun simctl status_bar "$SIM" override --time "$(date +%l:%M | tr -d ' ')" && sleep 1
  xcrun simctl io "$SIM" screenshot "$RAW/$screen.png" 2>/dev/null
done
xcrun simctl status_bar "$SIM" clear

echo "› Composing"
swiftc -O -parse-as-library "${0:A:h}/compose.swift" -o "$WORK/compose"
rm -f "$OUT"/*.png
"$WORK/compose" "$RAW" "$ROOT/fit/Assets.xcassets/AppIcon.appiconset/AppIcon.png" "$OUT"
rm -rf "$WORK"
