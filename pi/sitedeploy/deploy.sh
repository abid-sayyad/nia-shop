#!/usr/bin/env bash
# Deploy a built site with automatic rollback.
#   deploy.sh <site> <site.tar.gz> [label]
# The tarball holds the built site (index.html at its top). Nothing changes for visitors
# until the new release is unpacked and checked; if the check after the switch fails,
# the previous release goes straight back live and this exits non-zero (red X in GitHub).
source "$(dirname "$(readlink -f "$0")")/lib.sh"

load_site "${1:-}"
TARBALL="${2:?usage: deploy.sh <site> <site.tar.gz> [label]}"
LABEL="${3:-manual}"
[[ "$LABEL" =~ ^[A-Za-z0-9._-]{1,40}$ ]] || die "bad label '$LABEL'"
[[ -s "$TARBALL" ]] || die "tarball $TARBALL is missing or empty"
take_lock

NEW="$RELEASES/$(date -u +%Y%m%d-%H%M%S)-$LABEL"
mkdir -p "$NEW"
log "unpacking $LABEL"
if ! tar -xzf "$TARBALL" -C "$NEW" --no-same-owner --no-same-permissions; then
  mv -T "$NEW" "$NEW.failed"; die "could not unpack $TARBALL; nothing changed"
fi
if [[ ! -s "$NEW/index.html" ]]; then
  mv -T "$NEW" "$NEW.failed"; die "release has no index.html; nothing changed"
fi
chmod -R u+rwX,go+rX,go-w "$NEW"

PREV="$(current_release)"
switch_to "$NEW"

if healthcheck "$LABEL"; then
  echo "$NEW" > "$ROOT/last-good"
  log "deploy of $LABEL is live and healthy"
  prune
  exit 0
fi

log "new release failed its check, putting the previous one back"
if [[ -n "$PREV" && -d "$PREV" ]]; then
  switch_to "$PREV"
  if healthcheck; then log "rolled back to $(basename "$PREV")"
  else log "WARNING: the previous release fails its check too; is Caddy running?"; fi
else
  rm -f "$ROOT/current"
  log "WARNING: there was no previous release to go back to"
fi
mv -T "$NEW" "$NEW.failed"
prune
exit 1
