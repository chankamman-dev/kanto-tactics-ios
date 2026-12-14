#!/bin/bash
set -eo pipefail
dest="generic/platform=iOS"
if [[ "$1" == "iphonesimulator" ]]; then dest="generic/platform=iOS Simulator"; fi
xcodebuild -quiet -project KantoTactics.xcodeproj -scheme KantoTactics \
  -configuration "$2" -sdk "$1" -destination "$dest" -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
