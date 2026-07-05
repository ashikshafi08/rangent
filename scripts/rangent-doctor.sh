#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

APP_PATH="${RANGENT_APP_PATH:-$HOME/Applications/Rangent.app}"
BRIDGE_SOCKET="${RANGENT_BRIDGE_SOCKET:-/tmp/rangent-bridge.sock}"
ENV_FILE="${RANGENT_ENV_FILE:-$REPO_ROOT/.env}"
STRICT="${RANGENT_DOCTOR_STRICT:-1}"
SKIP_LAUNCHCTL="${RANGENT_DOCTOR_SKIP_LAUNCHCTL:-0}"
PLIST_BUDDY="/usr/libexec/PlistBuddy"

failures=0

main() {
  echo "Rangent Doctor"
  echo "repo root: $REPO_ROOT"
  echo "app path: $APP_PATH"
  report_app
  report_process
  report_socket
  report_permissions
  report_env

  if [[ "$STRICT" != "0" && "$failures" -gt 0 ]]; then
    exit 1
  fi
}

report_app() {
  if [[ -d "$APP_PATH" ]]; then
    echo "app exists: yes"
  else
    echo "app exists: no"
    mark_failure
    return
  fi

  local info_path="$APP_PATH/Contents/Info.plist"
  if [[ -f "$info_path" ]]; then
    echo "bundle id: $("$PLIST_BUDDY" -c 'Print :CFBundleIdentifier' "$info_path" 2>/dev/null || echo unknown)"
  else
    echo "bundle id: missing Info.plist"
    mark_failure
  fi

  local authority
  local codesign_output
  codesign_output="$(codesign -dv --verbose=4 "$APP_PATH" 2>&1 || true)"
  authority="$(awk -F= '/^Authority=/ { print $2; exit }' <<< "$codesign_output")"
  if [[ -n "$authority" ]]; then
    echo "codesign authority: $authority"
  else
    echo "codesign authority: missing"
    mark_failure
  fi
}

report_process() {
  local executable_path="$APP_PATH/Contents/MacOS/Rangent"
  local pid
  pid="$(pgrep -f "$executable_path" || true)"
  pid="${pid%%$'\n'*}"
  if [[ -z "$pid" ]]; then
    echo "process: not running"
    mark_failure
    return
  fi

  echo "process: pid $pid"
  echo "process path: $(ps -p "$pid" -o command=)"
}

report_socket() {
  if [[ ! -S "$BRIDGE_SOCKET" ]]; then
    echo "socket path: $BRIDGE_SOCKET"
    echo "socket alive: no"
    mark_failure
    return
  fi

  echo "socket path: $BRIDGE_SOCKET"
  local health
  health="$(bridge_request '{"id":"doctor-health","method":"bridge.health","params":{}}' || true)"
  if [[ "$health" == *'"ok":true'* ]]; then
    echo "socket alive: yes"
    echo "bridge.health: $health"
  else
    echo "socket alive: no"
    mark_failure
  fi
}

report_permissions() {
  if [[ ! -S "$BRIDGE_SOCKET" ]]; then
    echo "permissions.status: unavailable"
    return
  fi

  local permissions
  permissions="$(bridge_request '{"id":"doctor-permissions","method":"permissions.status","params":{}}' || true)"
  echo "permissions.status: $permissions"
  if [[ "$permissions" != *'"screenRecordingGranted":true'* ||
        "$permissions" != *'"accessibilityTrusted":true'* ]]; then
    mark_failure
  fi
}

report_env() {
  echo "env file: $ENV_FILE"
  if [[ -f "$ENV_FILE" ]]; then
    echo "env file exists: yes"
  else
    echo "env file exists: no"
  fi

  for key in "${ENV_KEYS[@]}"; do
    echo "$key: $(env_status "$key")"
  done
}

env_status() {
  local key="$1"
  if [[ -n "${!key:-}" ]]; then
    echo "set"
    return
  fi

  if [[ -f "$ENV_FILE" ]] && grep -Eq "^[[:space:]]*(export[[:space:]]+)?$key=" "$ENV_FILE"; then
    echo "set"
    return
  fi

  if [[ "$SKIP_LAUNCHCTL" != "1" ]] && [[ -n "$(launchctl getenv "$key" 2>/dev/null || true)" ]]; then
    echo "set"
    return
  fi

  echo "unset"
}

bridge_request() {
  local request="$1"
  printf '%s\n' "$request" | nc -U "$BRIDGE_SOCKET" 2>/dev/null
}

mark_failure() {
  failures=$((failures + 1))
}

ENV_KEYS=(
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
