#!/bin/bash
set -eo pipefail
device=$(xcrun simctl list devices available | awk -F '[()]' '/iPhone Duo/{id=$2} END {print id}')
test -n "$device"
mkdir -p build/results
bundle=com.kantotactics.app
xcrun simctl boot "$device" || true
git init -q "$RUNNER_TEMP/poses"
git -C "$RUNNER_TEMP/poses" fetch --depth 1 https://github.com/ChrisThoma/devicehubctl.git 698df0560293cdb16023b2e3d8a0039d6d347e31
git -C "$RUNNER_TEMP/poses" checkout -q --detach FETCH_HEAD
swift build --package-path "$RUNNER_TEMP/poses" -c release > build/pose-build.log
ctl="$RUNNER_TEMP/poses/.build/release/devicehubctl"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" build/DerivedData/Build/Products/Debug-iphonesimulator/KantoTactics.app
dir="$(xcrun simctl get_app_container "$device" "$bundle" data)/Documents"
mkdir -p "$dir"
cp -R Tests/fixture "$dir/"
launch(){
  if [[ -f "$dir/status.json" ]]; then mv "$dir/status.json" "$dir/previous.json"; fi
  xcrun simctl launch --terminate-running-process "$device" "$bundle" --probe -AppleLanguages '(zh-Hans)' "$@"
  sleep 4
}
record(){
  sleep 2
  cp "$dir/status.json" "build/results/$1.json"
  echo "$1 $(cat "$dir/status.json")"
}
snap(){
  record "$1"
  if grep -q 'loaded' "$dir/status.json"; then
    xcrun simctl io "$device" screenshot --display="$2" "build/results/$1.png"
  fi
}
sweep(){
  "$ctl" "$device" hinge "$1" 1
  sleep 2
}
sweep 0
launch
for n in {1..30}; do
  grep -q 'ahk3\|portrait\|landscape\|desktop' "$dir/status.json" && break
  sleep 1
done
sleep 5
record site
sweep 180
record site-open
sweep 0
record site-close
xcrun simctl terminate "$device" "$bundle" || true
sleep 3
launch --blocked
sleep 15
record cache
launch --fixture
snap local 1
"$ctl" "$device" touch 0.5 0.5 || true
record touched
sweep 180
snap open 3
sweep 118
snap book 3
sweep 0
snap closed 1
for key in outerTurn innerTurn; do
  if [[ "$key" == "innerTurn" ]]; then sweep 180; else sweep 0; fi
  if "$ctl" "$device" rotate; then
    if [[ "$key" == "innerTurn" ]]; then snap "$key" 3; else snap "$key" 1; fi
    "$ctl" "$device" rotate 3 || true
  fi
done
sweep 0
launch --fixture --panel
snap panel 1
sweep 180
snap panel-open 3
python3 Tests/results.py
