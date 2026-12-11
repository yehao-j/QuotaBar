#!/bin/bash
# Build, install, and launch QuotaBar on this Mac. Pass CONFIG, UNIVERSAL, etc.
# through to package_app.sh as environment variables.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME=QuotaBar.app
APP_ID=bar.quota.QuotaBar
APPLICATIONS_DIR="${QUOTABAR_APPLICATIONS_DIR:-/Applications}"
SOURCE="$ROOT/$APP_NAME"
TARGET="$APPLICATIONS_DIR/$APP_NAME"
STAGING=""

die() { echo "error: $*" >&2; exit 1; }
cleanup() {
  if [[ -n "$STAGING" && -d "$STAGING" ]]; then
    if [[ -e "$STAGING/previous.app" || -L "$STAGING/previous.app" ]]; then
      echo "error: previous app preserved at $STAGING/previous.app" >&2
    else
      rm -rf "$STAGING"
    fi
  fi
}
trap cleanup EXIT

verify_app() {
  local app="$1" identifier executable
  [[ -d "$app" && -f "$app/Contents/Info.plist" ]] || die "missing app bundle: $app"
  identifier=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist") \
    || die "cannot read bundle identifier: $app"
  [[ "$identifier" == "$APP_ID" ]] || die "unexpected bundle identifier in $app: $identifier"
  executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist") \
    || die "cannot read executable name: $app"
  [[ "$executable" == QuotaBar && -x "$app/Contents/MacOS/$executable" ]] \
    || die "missing executable in $app"
}

# pgrep matches only the executable name; lsof then confirms its exact installed
# executable path so other copies or similarly named processes are left alone.
installed_pids() {
  local pid files
  while IFS= read -r pid; do
    [[ -n "$pid" ]] || continue
    if ! files=$(lsof -a -p "$pid" -d txt -Fn 2>/dev/null); then
      kill -0 "$pid" 2>/dev/null || continue
      die "cannot inspect QuotaBar process $pid; installation was not changed"
    fi
    if printf '%s\n' "$files" | grep -Fxq "n$TARGET/Contents/MacOS/QuotaBar"; then
      printf '%s\n' "$pid"
    fi
  done < <(pgrep -x QuotaBar || true)
}

echo "Building $SOURCE"
"$ROOT/Scripts/package_app.sh" || die "packaging failed; existing installation and process were not changed"
verify_app "$SOURCE"

[[ -d "$APPLICATIONS_DIR" ]] || die "installation directory does not exist: $APPLICATIONS_DIR"
STAGING=$(mktemp -d "$APPLICATIONS_DIR/.QuotaBar.install.XXXXXXXX") \
  || die "cannot stage in $APPLICATIONS_DIR (check write permission)"
ditto "$SOURCE" "$STAGING/$APP_NAME" || die "could not copy new app; existing installation is untouched"
verify_app "$STAGING/$APP_NAME"

PIDS=$(installed_pids)
if [[ -n "$PIDS" ]]; then
  echo "Requesting the installed QuotaBar to quit (PID: $(tr '\n' ' ' <<< "$PIDS"))"
  # Address this installed bundle by path, not a possibly different copy with
  # the same name or bundle identifier.
  ESCAPED_TARGET=${TARGET//\\/\\\\}
  ESCAPED_TARGET=${ESCAPED_TARGET//\"/\\\"}
  osascript -e 'with timeout of 5 seconds' \
    -e "tell application \"$ESCAPED_TARGET\" to quit" \
    -e 'end timeout' || die "could not request QuotaBar to quit; installation was not changed"

  for ((attempt=0; attempt<15; attempt++)); do
    PIDS=$(installed_pids) || die "cannot inspect QuotaBar processes; installation was not changed"
    [[ -z "$PIDS" ]] && break
    sleep 1
  done
  PIDS=$(installed_pids) || die "cannot inspect QuotaBar processes; installation was not changed"
  [[ -z "$PIDS" ]] || die "QuotaBar did not exit within 15 seconds; installation was not changed"
fi

BACKUP="$STAGING/previous.app"
if [[ -e "$TARGET" || -L "$TARGET" ]]; then
  mv "$TARGET" "$BACKUP" || die "could not move existing installation; it remains at $TARGET"
fi
if ! mv "$STAGING/$APP_NAME" "$TARGET"; then
  if [[ -e "$BACKUP" || -L "$BACKUP" ]]; then
    mv "$BACKUP" "$TARGET" || die "install failed and restore failed; previous app is at $BACKUP"
  fi
  die "could not install new app; previous installation was restored"
fi

if ! open "$TARGET"; then
  # A failed launch should leave the previous app available for the next try.
  rm -rf "$TARGET"
  if [[ -e "$BACKUP" || -L "$BACKUP" ]]; then
    mv "$BACKUP" "$TARGET" || die "launch failed and restore failed; previous app is at $BACKUP"
  fi
  die "could not launch the new QuotaBar; previous installation was restored"
fi

rm -rf "$BACKUP"
echo "Installed and launched $TARGET"
