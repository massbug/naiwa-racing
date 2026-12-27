#!/usr/bin/env bash
# Finder layout adapted from massbug/naiwa-pointer 2ae2432 (MIT, see LICENSE.pointer).
set -euo pipefail

TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_INPUT="$1"
DMG="$2"
WORK_DIR="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/milky-rally-dmg.XXXXXX")"
STAGING="$WORK_DIR/staging"
RW_DMG="$WORK_DIR/layout.dmg"
RW_MOUNT="$WORK_DIR/mount"

cleanup() {
  local result=$?
  trap - EXIT
  if [[ -d "$RW_MOUNT" ]]; then
    hdiutil detach "$RW_MOUNT" -quiet 2>/dev/null || \
      hdiutil detach "$RW_MOUNT" -quiet -force 2>/dev/null || true
    # Keep recursive cleanup away from the image if both detach attempts failed.
    if [[ -d "$RW_MOUNT" ]] && ! rmdir "$RW_MOUNT"; then
      echo "Could not remove DMG mountpoint at $RW_MOUNT" >&2
      exit 1
    fi
  fi
  rm -rf "$WORK_DIR"
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Spotlight and other system services can briefly hold a new volume open.
# Only retry EBUSY on this job's private mount, never hide other errors.
detach_layout() {
  local pause result
  for pause in 0 2 4 8; do
    sleep "$pause"
    if hdiutil detach "$RW_MOUNT"; then
      return 0
    else
      result=$?
    fi
    [[ "$result" == 16 ]] || return "$result"
    echo "Layout disk is still busy (exit 16)." >&2
  done
  hdiutil detach "$RW_MOUNT" -force
}

echo '==> Staging DMG contents'
mkdir -p "$STAGING/.background"
# Preserve the app's code signature, symlinks, and extended attributes.
ditto "$APP_INPUT" "$STAGING/奶家国度.app"
# Finder resolves this on the installed Mac. Avoid AppKit and Swift on a
# headless signer, where requesting the Applications icon can block forever.
echo '==> Linking Applications'
ln -s /Applications "$STAGING/Applications"
cp "$TOOLS_DIR/installer.png" "$STAGING/.background/background.png"
cp "$APP_INPUT/Contents/Resources/icon.icns" "$STAGING/.VolumeIcon.icns"
chmod -R -P a+rX "$STAGING"

echo '==> Creating read-write DMG'
hdiutil create -volname '奶家国度' -srcfolder "$STAGING" \
  -format UDRW -fs HFS+ -ov "$RW_DMG" >/dev/null
mkdir "$RW_MOUNT"
echo '==> Mounting read-write DMG'
hdiutil attach "$RW_DMG" -readwrite -noverify -nobrowse -noautoopen -mountpoint "$RW_MOUNT"
echo '==> Writing Finder layout'
chflags hidden "$RW_MOUNT/.background" "$RW_MOUNT/.VolumeIcon.icns"
if command -v SetFile >/dev/null 2>&1; then
  SetFile -a V "$RW_MOUNT/.background" "$RW_MOUNT/.VolumeIcon.icns"
  SetFile -a C "$RW_MOUNT"
fi
python3 "$TOOLS_DIR/dmg_layout.py" "$RW_MOUNT"
echo '==> Detaching read-write DMG'
detach_layout
if [[ -d "$RW_MOUNT" ]]; then
  rmdir "$RW_MOUNT"
fi

echo '==> Compressing final DMG'
mkdir -p "$(dirname "$DMG")"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=6 -ov -o "$DMG" >/dev/null
