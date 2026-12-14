#!/bin/bash
set -eo pipefail
set -x
device="$DUO_ID"
ctl="$RUNNER_TEMP/ctl"
mkdir -p build/results
bundle=com.kantotactics.app
dir="$(xcrun simctl get_app_container "$device" "$bundle" data)/Documents"
mkdir -p "$dir"
cp -R Tests/fixture "$dir/"
launch(){
  if [[ -f "$dir/status.json" ]]; then mv "$dir/status.json" "$dir/previous.json"; fi
  xcrun simctl launch --terminate-running-process --stderr="$RUNNER_TEMP/testapp.log" "$device" "$bundle" --probe -AppleLanguages '(zh-Hans)' "$@"
  sleep 4
}
record(){
  sleep 2
  if [[ ! -s "$dir/status.json" ]]; then tail -25 "$RUNNER_TEMP/testapp.log"; exit 1; fi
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
rotate(){
  echo "$1" > "$dir/rotate.txt"
  sleep 3
}
sweep 0
launch
for n in {1..20}; do
  grep -Eq 'portrait|landscape|desktop' "$dir/status.json" && break
  sleep 1
done
sleep 5
record site
rotate landscape
record site-outer-landscape
sweep 180
record site-open
rotate portrait
record site-inner-portrait
rotate auto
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
rotate landscape
snap outerTurn 1
rotate auto
sweep 180
snap open 3
rotate portrait
snap innerTurn 3
rotate auto
sweep 118
snap book 3
sweep 0
snap closed 1
launch --fixture --panel
snap panel 1
sweep 180
snap panel-open 3
python3 Tests/results.py
