#!/usr/bin/env bash
set -euo pipefail

# Builds a signed RepoLens and installs it on the connected iPhone or iPad.
#
# Requires a device that is plugged in, unlocked, and has trusted this Mac.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

CONFIGURATION="Debug"
DEVICE_ID=""
for argument in "$@"; do
  case "$argument" in
    debug|Debug) CONFIGURATION="Debug" ;;
    release|Release) CONFIGURATION="Release" ;;
    *) DEVICE_ID="$argument" ;;
  esac
done

if [[ -z "$DEVICE_ID" ]]; then
  DEVICE_ID="$(xcrun devicectl list devices 2>/dev/null \
    | awk '$NF == "physical" && ($0 ~ / connected / || $0 ~ /available \(paired\)/) {
             for (i = 1; i <= NF; i++) {
               if ($i ~ /^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$/) {
                 print $i
                 exit
               }
             }
           }')"
fi

if [[ -z "$DEVICE_ID" ]]; then
  cat >&2 <<'MESSAGE'
No connected device found.

Plug the iPhone or iPad in, unlock it, and tap Trust if asked. Then run this
script, optionally passing an identifier from:

  xcrun devicectl list devices
MESSAGE
  exit 1
fi

echo "Building ${CONFIGURATION} for device ${DEVICE_ID}..."
xcodebuild -project "$PROJECT_ROOT/RepoLens.xcodeproj" \
  -scheme RepoLens \
  -configuration "$CONFIGURATION" \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$PROJECT_ROOT/DerivedDataDeviceSigned" \
  -allowProvisioningUpdates \
  build

APP="$PROJECT_ROOT/DerivedDataDeviceSigned/Build/Products/$CONFIGURATION-iphoneos/RepoLens.app"
echo "Installing ${APP}..."
xcrun devicectl device install app --timeout 900 --device "$DEVICE_ID" "$APP"

echo "Launching..."
xcrun devicectl device process launch \
  --device "$DEVICE_ID" \
  com.sergiiziborov.repolens

echo "RepoLens is on the device, built $CONFIGURATION."
