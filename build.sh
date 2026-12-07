#!/bin/zsh
# Build, sign (Personal Team, automatic) and install Shortcut Pad to /Applications.
#   ./build.sh            build + install
#   TEAM=XXXXXXXXXX ./build.sh   use another team
set -euo pipefail
cd "$(dirname "$0")"

# Team ID: env override, else first team Xcode knows about.
TEAM="${TEAM:-$(defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null \
  | grep -m1 'teamID' | sed -E 's/.*teamID = "?([A-Z0-9]+)"?;/\1/')}"
[[ -n "$TEAM" ]] || { echo "No Xcode team found. Sign in: Xcode → Settings → Accounts."; exit 1; }
echo "==> team $TEAM"

echo "==> build"
xcodebuild -project ShortcutPad.xcodeproj -target ShortcutPad -configuration Release \
  SYMROOT="$PWD/build" DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates build \
  | grep -E "error|warning: |BUILD (SUCCEEDED|FAILED)" | grep -v "^ld: warning" || true

APP="build/Release/ShortcutPad.app"
[[ -d "$APP/Contents/PlugIns/ShortcutPadWidget.appex" ]] || { echo "Build failed."; exit 1; }
codesign --verify --deep --strict "$APP"

echo "==> install"
pkill -x ShortcutPad 2>/dev/null || true
rm -rf /Applications/ShortcutPad.app
cp -R "$APP" /Applications/
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/ShortcutPad.app
pluginkit -a /Applications/ShortcutPad.app/Contents/PlugIns/ShortcutPadWidget.appex 2>/dev/null || true

# Publish the shortcut list for the widget's picker (no window: refresh URL quits by itself).
open -g "shortcutpad://refresh"
echo "==> done: right-click desktop → Edit Widgets… → search “Shortcut Pad”"
