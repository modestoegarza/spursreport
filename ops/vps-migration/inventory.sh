#!/bin/bash
# Read-only inventory of the Namecheap VPS (server1.dunkdigest.com).
# Prints a manifest. Does not print passwords, keys, or file contents.
set -euo pipefail

DB_APP="/var/www/dunkdigest/backend/dunkdigest.db"
ENV_FILE="/var/www/dunkdigest/backend/.env"

line() { printf '%s=%s\n' "$1" "$2"; }

echo "# vps-inventory $(date -u +%Y-%m-%dT%H:%M:%SZ)"
line hostname "$(hostname -f 2>/dev/null || hostname)"
line ipv4 "$(hostname -I 2>/dev/null | awk '{print $1}')"
line os "$(. /etc/os-release && echo "$PRETTY_NAME")"
if [[ -x /usr/local/cpanel/cpanel ]]; then
  line cpanel "$(/usr/local/cpanel/cpanel -V 2>/dev/null | awk '{print $1}')"
else
  line cpanel "absent"
fi
line disk_used "$(df -B1 / | awk 'NR==2 {print $3}')"
line disk_avail "$(df -B1 / | awk 'NR==2 {print $4}')"

echo "# domains"
if [[ -f /etc/userdatadomains ]]; then
  while IFS= read -r row; do
    domain="${row%%:*}"
    echo "domain=${domain}"
  done < /etc/userdatadomains
fi

echo "# mysql"
if command -v mariadb >/dev/null 2>&1; then
  mariadb -N -e "SELECT table_schema, COUNT(*), COALESCE(SUM(data_length+index_length),0) FROM information_schema.tables WHERE table_schema LIKE 'dunkiqsc%' GROUP BY table_schema ORDER BY table_schema;" \
    | while read -r schema tables bytes; do
        echo "mysql_schema=${schema} tables=${tables} bytes=${bytes}"
      done
  for spec in \
    "dunkiqsc_dunkdigest wpme_posts" \
    "dunkiqsc_despco24569 wpme_posts" \
    "dunkiqsc_wp328 wpb1_posts"
  do
    schema="${spec%% *}"
    table="${spec##* }"
    count="$(mariadb -N -e "SELECT COUNT(*) FROM \`${schema}\`.\`${table}\`;" 2>/dev/null || echo missing)"
    echo "mysql_rows=${schema}.${table} ${count}"
  done
fi

echo "# sqlite"
if [[ -f "$DB_APP" ]]; then
  line sqlite_bytes "$(stat -c %s "$DB_APP")"
  line sqlite_sha256 "$(sha256sum "$DB_APP" | awk '{print $1}')"
  sqlite3 "$DB_APP" "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name;" \
    | while read -r table; do
        count="$(sqlite3 "$DB_APP" "SELECT COUNT(*) FROM \"${table}\";")"
        echo "sqlite_rows=${table} ${count}"
      done
else
  line sqlite_bytes 0
fi

echo "# files"
for path in \
  /home/dunkiqsc \
  /home/dunkiqsc/public_html/wp-content/uploads \
  /home/dunkiqsc/demo.spursreport.com/wp-content/uploads \
  /home/dunkiqsc/mail \
  /home/dunkiqsc/softaculous_backups \
  /var/www/dunkdigest \
  /var/www/dunkdigest/media \
  /var/www/dunkdigest/backend \
  /home/hermes
do
  if [[ -e "$path" ]]; then
    echo "path_bytes=${path} $(du -sb "$path" | awk '{print $1}')"
  else
    echo "path_bytes=${path} missing"
  fi
done

uploads_dunk="$(find /home/dunkiqsc/public_html/wp-content/uploads -type f 2>/dev/null | wc -l | awk '{print $1}')"
uploads_demo="$(find /home/dunkiqsc/demo.spursreport.com/wp-content/uploads -type f 2>/dev/null | wc -l | awk '{print $1}')"
media_files="$(find /var/www/dunkdigest/media -type f 2>/dev/null | wc -l | awk '{print $1}')"
mail_files="$(find /home/dunkiqsc/mail/dunkdigest.com/legal/cur /home/dunkiqsc/mail/dunkdigest.com/legal/new -type f 2>/dev/null | wc -l | awk '{print $1}')"
line upload_files_dunkdigest "$uploads_dunk"
line upload_files_demo "$uploads_demo"
line media_files "$media_files"
line mailbox_legal_messages "$mail_files"

echo "# app"
if [[ -f "$ENV_FILE" ]]; then
  line env_bytes "$(stat -c %s "$ENV_FILE")"
  grep -E '^[A-Z0-9_]+=' "$ENV_FILE" | cut -d= -f1 | while read -r key; do
    echo "env_key=${key}"
  done
else
  line env_bytes missing
fi
if [[ -d /var/www/dunkdigest/.git ]]; then
  git -C /var/www/dunkdigest status -sb | head -1 | sed 's/^/git_status=/'
  git -C /var/www/dunkdigest rev-parse HEAD | sed 's/^/git_head=/'
fi
if systemctl cat dunkdigest.service >/dev/null 2>&1; then
  line systemd_unit present
  line systemd_active "$(systemctl is-active dunkdigest.service || true)"
else
  line systemd_unit absent
fi
if [[ -f /etc/apache2/conf.d/includes/dunkdigest-proxy.conf ]]; then
  line apache_proxy_include present
else
  line apache_proxy_include absent
fi

echo "# end"
