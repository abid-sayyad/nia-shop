#!/usr/bin/env bash
# Shared helpers for the sitedeploy scripts. Sourced, not run.
# Layout per site:  /srv/sites/<site>/releases/<stamp>-<label>/   one folder per deploy
#                   /srv/sites/<site>/current  -> releases/<the live one>   (Caddy serves this)
#                   /srv/sites/<site>/last-good  path of the last release that passed its check

set -Eeuo pipefail

SITES_ROOT="${SITEDEPLOY_ROOT:-/srv/sites}"
CONF_DIR="${SITEDEPLOY_CONF:-/etc/sitedeploy}"

log() { printf '%s [%s] %s\n' "$(date -u +%FT%TZ)" "${SITE:-sitedeploy}" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

load_site() {
  SITE="${1:?site name missing}"
  [[ "$SITE" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "bad site name '$SITE'"
  local conf="$CONF_DIR/$SITE.env"
  [[ -r "$conf" ]] || die "no config at $conf"
  # Defaults, then the site's own settings.
  HOST=""; HEALTH_PATHS="/"; HEALTH_TEXT=""; KEEP=5
  CHECK_MODE="tunnel"; CHECK_PORT=8080; CHECK_TIMEOUT=10; CHECK_TRIES=3
  # shellcheck disable=SC1090
  source "$conf"
  [[ -n "$HOST" ]] || die "HOST is not set in $conf"
  ROOT="$SITES_ROOT/$SITE"
  RELEASES="$ROOT/releases"
  mkdir -p "$RELEASES"
}

take_lock() {
  exec 9>>"$ROOT/.lock"
  flock -w 600 9 || die "another deploy or rollback is still running"
}

current_release() { if [[ -L "$ROOT/current" ]]; then readlink -f "$ROOT/current" || true; fi; }

# Point "current" at a release in one atomic rename, so visitors never see a half state.
switch_to() {
  local target="$1"
  [[ -d "$target" ]] || die "release $target does not exist"
  ln -sfn "$target" "$ROOT/current.tmp"
  mv -Tf "$ROOT/current.tmp" "$ROOT/current"
  log "now serving $(basename "$target")"
}

# Fetch one path through Caddy on this Pi, the same way visitors reach it.
fetch() {
  local path="$1" out="$2"
  if [[ "$CHECK_MODE" == "direct" ]]; then
    curl -fsS --max-time "$CHECK_TIMEOUT" -o "$out" \
      --resolve "$HOST:443:127.0.0.1" "https://$HOST$path"
  else
    curl -fsS --max-time "$CHECK_TIMEOUT" -o "$out" \
      -H "Host: $HOST" "http://127.0.0.1:$CHECK_PORT$path"
  fi
}

# Passes when every HEALTH_PATHS entry answers 200, the home page has HEALTH_TEXT,
# and (when a label is given) /version.txt names that label.
healthcheck() {
  local expect="${1:-}" tmp try ok path
  tmp="$(mktemp)"
  for ((try = 1; try <= CHECK_TRIES; try++)); do
    ok=1
    for path in $HEALTH_PATHS; do
      if ! fetch "$path" "$tmp"; then log "check: $path failed (try $try)"; ok=0; break; fi
      if [[ "$path" == "/" && -n "$HEALTH_TEXT" ]] && ! grep -qF "$HEALTH_TEXT" "$tmp"; then
        log "check: home page is missing \"$HEALTH_TEXT\" (try $try)"; ok=0; break
      fi
    done
    if ((ok)) && [[ -n "$expect" ]]; then
      if ! fetch /version.txt "$tmp" || ! grep -qF "$expect" "$tmp"; then
        log "check: /version.txt does not show $expect (try $try)"; ok=0
      fi
    fi
    ((ok)) && { rm -f "$tmp"; return 0; }
    sleep 2
  done
  rm -f "$tmp"
  return 1
}

# Keep the live release, the last good one and $KEEP earlier releases, plus 3 failed ones.
prune() {
  local cur good n=0 r
  cur="$(current_release)"; good="$(cat "$ROOT/last-good" 2>/dev/null || true)"
  while IFS= read -r r; do
    [[ "$r" == "$cur" || "$r" == "$good" ]] && continue
    n=$((n + 1)); ((n > KEEP)) && { rm -rf -- "$r"; log "pruned $(basename "$r")"; }
  done < <(find "$RELEASES" -mindepth 1 -maxdepth 1 -type d ! -name '*.failed' | sort -r)
  n=0
  while IFS= read -r r; do
    n=$((n + 1)); ((n > 3)) && rm -rf -- "$r"
  done < <(find "$RELEASES" -mindepth 1 -maxdepth 1 -type d -name '*.failed' | sort -r)
  return 0
}
