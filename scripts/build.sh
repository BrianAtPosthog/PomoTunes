#!/bin/zsh
# Command-line build of the full Xcode project (app + widget) with Xcode installed.
#   scripts/build.sh            # Debug build, signed with whatever team is selected in Xcode
#   scripts/build.sh --no-sign  # Compile-only check with signing disabled (no Apple ID needed)
set -euo pipefail
cd "$(dirname "$0")/.."
if ! xcodebuild -version >/dev/null 2>&1 && [[ ! -x /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild ]]; then
  echo "xcodebuild isn't available. Install Xcode from the App Store, open it once, then run:"
  echo "  sudo xcode-select -s /Applications/Xcode.app"
  exit 1
fi
EXTRA=()
if [[ "${1:-}" == "--no-sign" ]]; then
  EXTRA=(CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" CODE_SIGN_ENTITLEMENTS="")
fi
# Fall back to Xcode.app directly when the system default is still the Command Line Tools.
if [[ -z "${DEVELOPER_DIR:-}" && -x /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
xcodebuild -project PomoTunes.xcodeproj -scheme PomoTunes -configuration Debug \
  -derivedDataPath build/DerivedData "${EXTRA[@]}" build | tail -40
echo
echo "App: build/DerivedData/Build/Products/Debug/PomoTunes.app"
