#!/usr/bin/env bash
# Run by site-watchdog.timer (as root) every few minutes.
# If a site stops answering: restart Caddy once; if it still fails, roll that site back
# to the newest earlier release that passes (as the deploy user).
source "$(dirname "$(readlink -f "$0")")/lib.sh"
HERE="$(dirname "$(readlink -f "$0")")"
DEPLOY_USER="${SITEDEPLOY_USER:-deploy}"

mapfile -t sites < <(find "$CONF_DIR" -maxdepth 1 -name '*.env' -printf '%f\n' | sed 's/\.env$//' | sort)
failing=()
for s in "${sites[@]}"; do "$HERE/healthcheck.sh" "$s" 2>/dev/null || failing+=("$s"); done
((${#failing[@]})) || exit 0

log "failing: ${failing[*]}; restarting caddy"
systemctl restart caddy || true
sleep 5
for s in "${failing[@]}"; do
  if "$HERE/healthcheck.sh" "$s"; then log "$s recovered after the restart"; continue; fi
  log "$s still failing, rolling back"
  runuser -u "$DEPLOY_USER" -- "$HERE/rollback.sh" "$s" || log "rollback of $s did not find a healthy release"
done
