#!/bin/bash
# Build a restorable archive of everything on this VPS that a cPanel
# account transfer does not cover by itself.
#
# Safe to run while the sites stay up. It only writes under /backup.
# It does not change DNS, delete data, or restart services.
#
# Usage (as root on the current server):
#   ./pack.sh
#   ./pack.sh /backup/vps-move-custom
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
DEST="${1:-/backup/vps-move-${STAMP}}"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Run as root on the VPS." >&2
  exit 1
fi

avail="$(df -B1 /backup 2>/dev/null | awk 'NR==2 {print $4}')"
if [[ -z "$avail" ]]; then
  avail="$(df -B1 / | awk 'NR==2 {print $4}')"
fi
# The account home is about 13G, hermes about 7G, and the app under 1G
# once logs and the virtualenv are left out. Keep a wide margin.
need=$((40 * 1024 * 1024 * 1024))
if [[ "$avail" -lt "$need" ]]; then
  echo "Not enough free space for the archive (have ${avail} bytes)." >&2
  exit 1
fi

mkdir -p "$DEST"
echo "Writing archive to ${DEST}"

# Consistent snapshot of the API database. A plain file copy can catch
# a write in progress because the scheduler updates this file all day.
sqlite3 /var/www/dunkdigest/backend/dunkdigest.db ".backup '${DEST}/dunkdigest.db'"
sha256sum "${DEST}/dunkdigest.db" > "${DEST}/dunkdigest.db.sha256"

# Application code, media, .env, and the git history (the checkout is
# 18 commits ahead of GitHub). Skip the virtualenv and API logs; both
# can be recreated and the logs are multi-gigabyte.
tar -C /var/www \
  --exclude='dunkdigest/venv' \
  --exclude='dunkdigest/backend/logs' \
  --exclude='__pycache__' \
  --exclude='*.pyc' \
  -czf "${DEST}/var-www-dunkdigest.tar.gz" \
  dunkdigest
sha256sum "${DEST}/var-www-dunkdigest.tar.gz" > "${DEST}/var-www-dunkdigest.tar.gz.sha256"

install -m 0644 /etc/systemd/system/dunkdigest.service "${DEST}/dunkdigest.service"
if [[ -f /etc/apache2/conf.d/includes/dunkdigest-proxy.conf ]]; then
  install -m 0644 /etc/apache2/conf.d/includes/dunkdigest-proxy.conf "${DEST}/dunkdigest-proxy.conf"
fi

# Hermes is an agent home, not a website. Skip package caches only.
if [[ -d /home/hermes ]]; then
  tar -C /home \
    --exclude='hermes/.cache' \
    --exclude='hermes/.npm' \
    --exclude='hermes/.hermes/cache' \
    -czf "${DEST}/home-hermes.tar.gz" \
    hermes
  sha256sum "${DEST}/home-hermes.tar.gz" > "${DEST}/home-hermes.tar.gz.sha256"
fi

# cPanel account: home, mail, MySQL, DNS zone, SSL, cron, Apache userdata.
# This is the piece WHM Transfer / restorepkg knows how to put back.
if [[ ! -x /usr/local/cpanel/scripts/pkgacct ]]; then
  echo "pkgacct is not installed; cPanel account was not packed." >&2
  exit 1
fi
/usr/local/cpanel/scripts/pkgacct dunkiqsc "$DEST"
pkg=""
for candidate in "${DEST}/cpmove-dunkiqsc.tar.gz" "${DEST}/cpmove-dunkiqsc.tar"; do
  if [[ -f "$candidate" ]]; then
    pkg="$candidate"
    break
  fi
done
if [[ -z "$pkg" ]]; then
  echo "pkgacct finished without a cpmove-dunkiqsc archive in ${DEST}." >&2
  exit 1
fi
sha256sum "$pkg" > "${pkg}.sha256"

# Manifest describes this archive. SQLite lines come from the snapshot,
# not the live file, because the scheduler keeps writing dunkdigest.db.
"$ROOT/inventory.sh" | awk '
  /^# sqlite$/ {skip=1; next}
  /^# / {skip=0}
  skip {next}
  /^sqlite_/ {next}
  {print}
' > "${DEST}/MANIFEST.txt"
{
  echo "# sqlite"
  echo "sqlite_bytes=$(stat -c %s "${DEST}/dunkdigest.db")"
  echo "sqlite_sha256=$(awk '{print $1}' "${DEST}/dunkdigest.db.sha256")"
  sqlite3 "${DEST}/dunkdigest.db" "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name;" \
    | while read -r table; do
        count="$(sqlite3 "${DEST}/dunkdigest.db" "SELECT COUNT(*) FROM \"${table}\";")"
        echo "sqlite_rows=${table} ${count}"
      done
} >> "${DEST}/MANIFEST.txt"

{
  echo "# archives"
  find "$DEST" -maxdepth 1 -type f ! -name 'MANIFEST.txt' -printf '%f %s\n' | sort
} >> "${DEST}/MANIFEST.txt"

echo "Archive ready: ${DEST}"
du -sh "$DEST"/* | sort -h
