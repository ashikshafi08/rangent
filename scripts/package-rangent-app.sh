#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

APP_PATH="${RANGENT_APP_PATH:-$HOME/Applications/Rangent.app}"
PACKAGE_PATH="${RANGENT_SWIFT_PACKAGE_PATH:-$REPO_ROOT/apps/mac/Rangent}"
PRODUCT_NAME="${RANGENT_SWIFT_PRODUCT:-RangentApp}"
EXECUTABLE_NAME="${RANGENT_APP_EXECUTABLE:-Rangent}"
BRIDGE_SOCKET="${RANGENT_BRIDGE_SOCKET:-/tmp/rangent-bridge.sock}"
ENV_FILE="${RANGENT_ENV_FILE:-$REPO_ROOT/.env}"
DRY_RUN="${RANGENT_DRY_RUN:-0}"
PLIST_BUDDY="/usr/libexec/PlistBuddy"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

main() {
  local identity
  identity="${RANGENT_CODESIGN_IDENTITY:-$(detect_codesign_identity)}"
  if [[ -z "$identity" ]]; then
    identity="-"
  fi

  echo "Packaging Rangent.app"
  echo "repo root: $REPO_ROOT"
  echo "app path: $APP_PATH"
  echo "codesign identity: $identity"

  run swift build --package-path "$PACKAGE_PATH" -c release --product "$PRODUCT_NAME"
  stop_running_app
  install_bundle
  sign_bundle "$identity"
  run "$LSREGISTER" -f "$APP_PATH"
  configure_launch_env
  run open "$APP_PATH"
  check_permissions
}

detect_codesign_identity() {
  security find-identity -v -p codesigning 2>/dev/null |
    awk -F '"' '/Apple Development/ { print $2; exit }'
}

stop_running_app() {
  local executable_path="$APP_PATH/Contents/MacOS/$EXECUTABLE_NAME"
  if [[ "$DRY_RUN" == "1" ]]; then
    echo "+ pkill -f $executable_path || true"
    return
  fi

  pkill -f "$executable_path" || true
}

install_bundle() {
  local binary_path="$PACKAGE_PATH/.build/release/$PRODUCT_NAME"
  local contents_path="$APP_PATH/Contents"
  local macos_path="$contents_path/MacOS"
  local resources_path="$contents_path/Resources"
  local info_path="$contents_path/Info.plist"

  run rm -rf "$APP_PATH"
  run mkdir -p "$macos_path" "$resources_path"
  run cp "$binary_path" "$macos_path/$EXECUTABLE_NAME"
  run rm -f "$info_path"
  run plutil -create xml1 "$info_path"
  plist_add "$info_path" CFBundleName string Rangent
  plist_add "$info_path" CFBundleDisplayName string Rangent
  plist_add "$info_path" CFBundleIdentifier string dev.rangent.mac
  plist_add "$info_path" CFBundleVersion string 0.0.1
  plist_add "$info_path" CFBundleShortVersionString string 0.0.1
  plist_add "$info_path" CFBundleExecutable string "$EXECUTABLE_NAME"
  plist_add "$info_path" CFBundlePackageType string APPL
  plist_add "$info_path" LSUIElement bool true
  plist_add "$info_path" NSHighResolutionCapable bool true
}

plist_add() {
  local info_path="$1"
  local key="$2"
  local type="$3"
  local value="$4"
  run "$PLIST_BUDDY" -c "Add :$key $type $value" "$info_path"
}

sign_bundle() {
  local identity="$1"
  run codesign --force --deep --sign "$identity" "$APP_PATH"
  run codesign --verify --deep --strict --verbose=2 "$APP_PATH"
}

configure_launch_env() {
  if [[ ! -f "$ENV_FILE" ]]; then
    echo "env file: missing ($ENV_FILE)"
    return
  fi

  echo "env file: $ENV_FILE"
  if [[ "$DRY_RUN" == "1" ]]; then
    for key in "${LAUNCH_ENV_KEYS[@]}"; do
      if env_file_has_key "$key"; then
        echo "+ launchctl setenv $key [redacted]"
      fi
    done
    return
  fi

  set -a
  # shellcheck source=/dev/null
  . "$ENV_FILE"
  set +a

  for key in "${LAUNCH_ENV_KEYS[@]}"; do
    local value="${!key:-}"
    if [[ -n "$value" ]]; then
      launchctl setenv "$key" "$value"
    fi
  done
}

env_file_has_key() {
  local key="$1"
  grep -Eq "^[[:space:]]*(export[[:space:]]+)?$key=" "$ENV_FILE"
}

check_permissions() {
  local request='{"id":"permissions.status","method":"permissions.status","params":{}}'
  echo "waiting for bridge permissions.status"
  if [[ "$DRY_RUN" == "1" ]]; then
    echo "+ printf '%s\\n' '$request' | nc -U $BRIDGE_SOCKET"
    return
  fi

  local response
  for _ in {1..40}; do
    if [[ -S "$BRIDGE_SOCKET" ]]; then
      response="$(printf '%s\n' "$request" | nc -U "$BRIDGE_SOCKET" 2>/dev/null || true)"
      if [[ "$response" == *'"ok":true'* ]]; then
        echo "permissions.status: $response"
        return
      fi
    fi
    sleep 0.25
  done

  echo "permissions.status: unavailable after waiting for $BRIDGE_SOCKET"
  return 1
}

run() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '+'
    printf ' %q' "$@"
    printf '\n'
    return
  fi

  "$@"
}

LAUNCH_ENV_KEYS=(
  AI_GATEWAY_API_KEY
  RANGENT_DEFAULT_LEASE_ID
  RANGENT_DEV_LEASE_ID
  RANGENT_DEV_LEASE_ALLOWED_METHODS
  RANGENT_DEV_LEASE_ALLOWED_APPS
  RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS
  RANGENT_DEV_LEASE_TTL_SECONDS
  RANGENT_RUN_LIVE_SMOKE_EVAL
)

main "$@"
