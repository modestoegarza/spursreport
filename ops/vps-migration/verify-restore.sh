#!/bin/bash
# Compare a restored server with the manifest written by pack.sh.
# Run this on the NEW server after restorepkg and the extra tarballs
# are in place, and before any DNS change.
#
# Usage:
#   ./verify-restore.sh /root/vps-move-XXXX/MANIFEST.txt
set -euo pipefail

MANIFEST="${1:-}"
if [[ -z "$MANIFEST" || ! -f "$MANIFEST" ]]; then
  echo "Usage: $0 /path/to/MANIFEST.txt" >&2
  exit 1
fi

fail=0
ok() { printf 'OK   %s\n' "$1"; }
bad() { printf 'MISS %s\n' "$1"; fail=1; }

want() {
  # want KEY  -> value from a line "KEY=value" or "KEY value-with-spaces" after the first token
  awk -F= -v k="$1" '$1==k {print substr($0, length(k)+2); exit}' "$MANIFEST"
}

echo "Checking against ${MANIFEST}"

for domain in $(awk -F= '$1=="domain" {print $2}' "$MANIFEST"); do
  if grep -q "^${domain}:" /etc/userdomains 2>/dev/null || grep -q "^${domain}:" /etc/userdatadomains 2>/dev/null; then
    ok "domain ${domain}"
  else
    bad "domain ${domain}"
  fi
done

if command -v mariadb >/dev/null 2>&1; then
  while read -r spec; do
    [[ -z "$spec" ]] && continue
    schema_table="${spec%% *}"
    expected="${spec##* }"
    schema="${schema_table%%.*}"
    table="${schema_table##*.}"
    got="$(mariadb -N -e "SELECT COUNT(*) FROM \`${schema}\`.\`${table}\`;" 2>/dev/null || echo missing)"
    if [[ "$got" == "$expected" ]]; then
      ok "mysql ${schema_table} ${got}"
    else
      bad "mysql ${schema_table} expected ${expected} got ${got}"
    fi
  done < <(awk -F= '$1=="mysql_rows" {print substr($0, index($0,"=")+1)}' "$MANIFEST")
else
  bad "mariadb client missing"
fi

DB="/var/www/dunkdigest/backend/dunkdigest.db"
if [[ ! -f "$DB" ]]; then
  bad "sqlite database missing at ${DB}"
else
  expected_sha="$(want sqlite_sha256)"
  # The packed snapshot is authoritative. The live file on the old server
  # keeps changing, so this check is meaningful on the new server only
  # when the restored file is still the snapshot.
  got_sha="$(sha256sum "$DB" | awk '{print $1}')"
  if [[ -n "$expected_sha" && "$got_sha" == "$expected_sha" ]]; then
    ok "sqlite sha256"
  else
    echo "NOTE sqlite sha256 differs (expected ${expected_sha} got ${got_sha})"
    echo "     Row counts below are the real check if the app has already been writing."
  fi
  while read -r spec; do
    [[ -z "$spec" ]] && continue
    table="${spec%% *}"
    expected="${spec##* }"
    got="$(sqlite3 "$DB" "SELECT COUNT(*) FROM \"${table}\";" 2>/dev/null || echo missing)"
    if [[ "$got" == "$expected" ]]; then
      ok "sqlite ${table} ${got}"
    else
      bad "sqlite ${table} expected ${expected} got ${got}"
    fi
  done < <(awk -F= '$1=="sqlite_rows" {print substr($0, index($0,"=")+1)}' "$MANIFEST")
fi

check_count() {
  local key="$1" path="$2"
  local expected got
  expected="$(want "$key")"
  got="$(find "$path" -type f 2>/dev/null | wc -l | awk '{print $1}')"
  if [[ -n "$expected" && "$got" == "$expected" ]]; then
    ok "${key} ${got}"
  else
    bad "${key} expected ${expected} got ${got}"
  fi
}
check_count upload_files_dunkdigest /home/dunkiqsc/public_html/wp-content/uploads
check_count upload_files_demo /home/dunkiqsc/demo.spursreport.com/wp-content/uploads
check_count media_files /var/www/dunkdigest/media

if [[ -f /var/www/dunkdigest/backend/.env ]]; then
  ok "env file present ($(stat -c %s /var/www/dunkdigest/backend/.env) bytes)"
else
  bad "env file missing"
fi

if id www-data >/dev/null 2>&1 && [[ -d /var/www/dunkdigest/venv ]]; then
  ok "python virtualenv present"
else
  echo "NOTE virtualenv not built yet. On the new server:"
  echo "     python3 -m venv /var/www/dunkdigest/venv"
  echo "     /var/www/dunkdigest/venv/bin/pip install -r /var/www/dunkdigest/backend/requirements.txt"
fi

if systemctl is-active --quiet dunkdigest.service; then
  ok "dunkdigest.service active"
  code="$(curl -s -m 10 -o /tmp/dunkdigest-health.json -w '%{http_code}' http://127.0.0.1:8000/health || true)"
  if [[ "$code" == "200" ]] && grep -q '"database":"connected"' /tmp/dunkdigest-health.json; then
    ok "local health $(cat /tmp/dunkdigest-health.json)"
  else
    bad "local health HTTP ${code}"
  fi
else
  bad "dunkdigest.service is not active"
fi

mail_expected="$(want mailbox_legal_messages)"
mail_got="$(find /home/dunkiqsc/mail/dunkdigest.com/legal/cur /home/dunkiqsc/mail/dunkdigest.com/legal/new -type f 2>/dev/null | wc -l | awk '{print $1}')"
if [[ -n "$mail_expected" && "$mail_got" == "$mail_expected" ]]; then
  ok "legal mailbox messages ${mail_got}"
else
  bad "legal mailbox expected ${mail_expected} got ${mail_got}"
fi

echo
if [[ "$fail" -eq 0 ]]; then
  echo "Restore matches the manifest."
  echo "Next, test https://api.dunkdigest.com and https://admin.dunkdigest.com with a hosts-file override to this server."
  echo "Leave dunkdigest.com and www DNS where they are. Those names already serve the live site from shared hosting, not from this VPS."
else
  echo "Restore does not match the manifest. Do not change DNS yet."
  exit 1
fi
