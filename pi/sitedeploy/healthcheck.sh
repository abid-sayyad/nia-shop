#!/usr/bin/env bash
# Check one site, or every site:  healthcheck.sh [site]
source "$(dirname "$(readlink -f "$0")")/lib.sh"
rc=0
if [[ -n "${1:-}" ]]; then sites=("$1"); else
  mapfile -t sites < <(find "$CONF_DIR" -maxdepth 1 -name '*.env' -printf '%f\n' | sed 's/\.env$//' | sort)
fi
for s in "${sites[@]}"; do
  ( load_site "$s"; if healthcheck; then log "healthy"; else log "UNHEALTHY"; exit 1; fi ) || rc=1
done
exit $rc
