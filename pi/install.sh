#!/usr/bin/env bash
# One-time setup of the deploy scripts on the Pi. Run from this pi/ folder:
#   sudo bash install.sh
# Safe to run again: it never overwrites your /etc/sitedeploy/*.env or an existing Caddyfile
# without keeping a backup.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo"; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"
DEPLOY_USER=deploy

id "$DEPLOY_USER" >/dev/null 2>&1 || adduser --system --group --shell /bin/bash --home /home/$DEPLOY_USER $DEPLOY_USER

install -d -m 755 /opt/sitedeploy /etc/sitedeploy /var/log/caddy
install -m 755 "$HERE"/sitedeploy/*.sh /opt/sitedeploy/
chmod 644 /opt/sitedeploy/lib.sh
for s in shop blog; do
  [[ -e /etc/sitedeploy/$s.env ]] || install -m 644 "$HERE/sitedeploy/$s.env" /etc/sitedeploy/$s.env
  install -d -o $DEPLOY_USER -g $DEPLOY_USER -m 755 /srv/sites/$s /srv/sites/$s/releases
  touch /srv/sites/$s/.lock && chown $DEPLOY_USER:$DEPLOY_USER /srv/sites/$s/.lock
done
chmod 755 /srv /srv/sites
chown caddy:caddy /var/log/caddy 2>/dev/null || true

if [[ -f /etc/caddy/Caddyfile ]] && ! cmp -s "$HERE/Caddyfile" /etc/caddy/Caddyfile; then
  cp /etc/caddy/Caddyfile "/etc/caddy/Caddyfile.bak.$(date +%s)"
fi
install -m 644 "$HERE/Caddyfile" /etc/caddy/Caddyfile
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
systemctl reload caddy || systemctl restart caddy

install -m 644 "$HERE"/systemd/site-watchdog.service "$HERE"/systemd/site-watchdog.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now site-watchdog.timer
echo "Done. Next: install the GitHub runners as the '$DEPLOY_USER' user (see the guide)."
