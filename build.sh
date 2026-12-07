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
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
pkill -x ShortcutPad 2>/dev/null || true
rm -rf /Applications/ShortcutPad.app
cp -R "$APP" /Applications/
$LSREG -f /Applications/ShortcutPad.app
pluginkit -a /Applications/ShortcutPad.app/Contents/PlugIns/ShortcutPadWidget.appex 2>/dev/null || true

# xcodebuild registers the build copy with LaunchServices too; left there it
# answers shortcutpad:// URLs and becomes the login item. Drop it.
pluginkit -r "$PWD/$APP/Contents/PlugIns/ShortcutPadWidget.appex" 2>/dev/null || true
$LSREG -u "$PWD/$APP" 2>/dev/null || true
rm -rf "$APP"

# Start the resident helper from /Applications (registers itself as a login
# item and publishes the shortcut list for the widget).
open -g -a /Applications/ShortcutPad.app
echo "==> done: right-click desktop → Edit Widgets… → search “Shortcut Pad”"
