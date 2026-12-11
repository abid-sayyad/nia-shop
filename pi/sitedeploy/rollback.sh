#!/usr/bin/env bash
# Go back to an earlier release.
#   rollback.sh <site>              newest earlier release that passes its check
#   rollback.sh <site> <release>    that release (a folder name from --list)
#   rollback.sh <site> --list       show releases, newest first
source "$(dirname "$(readlink -f "$0")")/lib.sh"

load_site "${1:-}"
WANT="${2:-}"

if [[ "$WANT" == "--list" ]]; then
  cur="$(current_release)"
  find "$RELEASES" -mindepth 1 -maxdepth 1 -type d | sort -r | while IFS= read -r r; do
    mark="  "; [[ "$r" == "$cur" ]] && mark="* "
    echo "$mark$(basename "$r")"
  done
  exit 0
fi

take_lock
CUR="$(current_release)"
CUR_OK=0
[[ -n "$CUR" ]] && healthcheck && CUR_OK=1

if [[ -n "$WANT" ]]; then
  [[ "$WANT" =~ ^[A-Za-z0-9._-]+$ ]] || die "bad release name"
  candidates=("$RELEASES/$WANT")
else
  mapfile -t candidates < <(find "$RELEASES" -mindepth 1 -maxdepth 1 -type d ! -name '*.failed' | sort -r |
    while IFS= read -r r; do [[ -z "$CUR" || "$r" < "$CUR" ]] && echo "$r"; done)
fi
((${#candidates[@]})) || die "no earlier release to roll back to"

for c in "${candidates[@]}"; do
  switch_to "$c"
  if healthcheck; then
    echo "$c" > "$ROOT/last-good"
    # A release that was failing its check is set aside so it is never picked again.
    if ((CUR_OK == 0)) && [[ -n "$CUR" && -d "$CUR" && "$CUR" != *.failed ]]; then
      mv -T "$CUR" "$CUR.failed"; log "marked $(basename "$CUR") as failed"
    fi
    log "rolled back to $(basename "$c")"
    exit 0
  fi
  log "$(basename "$c") fails its check too"
done

[[ -n "$CUR" && -d "$CUR" ]] && switch_to "$CUR"
die "no release passed its check; left $(basename "${CUR:-none}") in place"
