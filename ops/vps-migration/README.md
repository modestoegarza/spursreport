# Namecheap VPS move

This is the checklist for moving `server1.dunkdigest.com` (Namecheap VPS Magnetar, `203.161.61.73`) if you take the new server. Nothing here changes DNS or deletes the current server.

The public site `https://dunkdigest.com` is **not** served by this VPS. It is on Namecheap shared hosting (`199.188.201.214`, LiteSpeed) and already has newer posts than the WordPress copies on the VPS. A move of the VPS must not point `dunkdigest.com` or `www` at the new machine.

What is actually live on the VPS today:

| Piece | Where | Why it matters |
| --- | --- | --- |
| DunkDigest API | `https://api.dunkdigest.com` → this VPS, port 8000 | Healthy, scheduler on, posts drafts to the live WordPress site |
| Admin app | `https://admin.dunkdigest.com` → same API | Same process |
| API database | `/var/www/dunkdigest/backend/dunkdigest.db` | SQLite. 1,244 articles, 482 drafts through Dec 5, 2026. Not inside the cPanel account |
| API secrets and media | `/var/www/dunkdigest/backend/.env`, `/var/www/dunkdigest/media` | 59 media files. The GitHub checkout is 18 commits ahead of `origin/main`, so GitHub is not a full copy |
| cPanel account `dunkiqsc` | `/home/dunkiqsc` (~13 GB) | Domains, mail, MySQL, the old WordPress trees |
| Mailbox | `legal@dunkdigest.com` | 4 messages |
| Hermes home | `/home/hermes` (~7.5 GB) | Agent data. No website and no running process. Still packed, minus caches |

cPanel's own backup job is turned off, and `/backup` was empty. A normal WHM "Transfer Tool" move would bring the `dunkiqsc` account and would **leave the API behind**, because the API lives in `/var/www/dunkdigest` and runs from `dunkdigest.service`.

## What the cPanel account contains

Domains on the account:

- `dunkdigest.com` (WordPress docroot; database `dunkiqsc_dunkdigest`; last post dated 2024-11-22, so this is an old copy)
- `demo.spursreport.com` (second WordPress tree; database `dunkiqsc_despco24569`; same 1,920 posts)
- `spursreport.com` (addon domain, almost empty on this server; public DNS points at `162.0.232.100`)
- `api.dunkdigest.com` and `admin.dunkdigest.com` (Apache proxies to the API)
- `server1.dunkdigest.com` (the machine itself)

MySQL also has a small leftover database, `dunkiqsc_wp328` (prefix `wpb1_`, site name "Sports News"). `pkgacct` includes it.

`spurs.report` is a separate domain at Namecheap (registrar DNS). It is not hosted on this VPS. Renew it on its own; the Dec 5, 2026 notice said it expires in 7 days.

## Archive already built

A full archive was written on the VPS on Dec 5, 2026 at 5:27 PM ET, while the API stayed up and its health check still returned `"database":"connected"`:

`/backup/vps-move-20261205T220737Z`

| File | Size | What it is |
| --- | ---: | --- |
| `cpmove-dunkiqsc.tar.gz` | 12 GB | cPanel account. pkgacct reported home 13.8 GB, 246,141 files, MySQL 218 MB |
| `dunkdigest.db` | 40 MB | Consistent API database snapshot. 1,244 articles, 482 drafts, 403,818 feed checks |
| `var-www-dunkdigest.tar.gz` | 419 MB | API code, git history, `.env`, media. No virtualenv, no API logs |
| `home-hermes.tar.gz` | 2.3 GB | Hermes home, without caches |
| `dunkdigest.service`, `dunkdigest-proxy.conf` | | The process and the Apache proxy |
| `MANIFEST.txt` | | Counts and checksums for the restore check |

Checksums of the 12 GB account archive, the database snapshot, the API tarball, and the Hermes tarball were recomputed and matched. The account archive contains the three MySQL dumps (`dunkiqsc_dunkdigest`, `dunkiqsc_despco24569`, `dunkiqsc_wp328`) and the `legal@dunkdigest.com` mailbox. Copy this directory off the VPS before the old server is cancelled. `/backup` is local to this machine, and cPanel's scheduled backup is turned off.

## Make a newer archive

On the current server, as root, if you want a fresh pack closer to the cutover:

```bash
bash /root/vps-migration/pack.sh
```

That writes `/backup/vps-move-<timestamp>/` and does not restart services:

1. A consistent SQLite snapshot (`sqlite3 .backup`), because the API is writing the file.
2. `var-www-dunkdigest.tar.gz` — code, `.git`, `.env`, media. Skips `venv` and `backend/logs` (about 4.4 GB that can be rebuilt or ignored).
3. `dunkdigest.service` and the Apache proxy include.
4. `home-hermes.tar.gz` — skips `.cache`, `.npm`, and `.hermes/cache`.
5. `cpmove-dunkiqsc.tar.gz` from cPanel `pkgacct` (home, mail, MySQL, DNS zone, certificates, cron, per-user Apache includes).
6. `MANIFEST.txt` with domain names, row counts, upload counts, and the snapshot checksum.

Copy that whole directory to the new server (and somewhere off the VPS as well) before the old server is cancelled.

## Put it on the new server

1. Order the new VPS with Ubuntu and the cPanel addon, same as this one (cPanel 138 is installed here). Do not cancel the old VPS yet.
2. Copy `/backup/vps-move-20261205T220737Z/` (or a newer pack) to the new machine, and keep a second copy that is not on either VPS.
3. Restore the account:

   ```bash
   /usr/local/cpanel/scripts/restorepkg /path/to/cpmove-dunkiqsc.tar.gz
   ```

4. Restore the API. Copy the SQLite snapshot over the database that came inside the tarball. The snapshot was taken with `sqlite3 .backup` and is the consistent copy; the file inside the tarball was read a few seconds later while the scheduler was still writing.

   ```bash
   tar -C /var/www -xzf var-www-dunkdigest.tar.gz
   cp -a dunkdigest.db /var/www/dunkdigest/backend/dunkdigest.db
   install -m 0644 dunkdigest.service /etc/systemd/system/dunkdigest.service
   python3 -m venv /var/www/dunkdigest/venv
   /var/www/dunkdigest/venv/bin/pip install -r /var/www/dunkdigest/backend/requirements.txt
   chown -R www-data:www-data /var/www/dunkdigest
   systemctl daemon-reload
   systemctl enable --now dunkdigest.service
   ```

   If `restorepkg` did not bring back `/etc/apache2/conf.d/includes/dunkdigest-proxy.conf`, install the copy from the archive. The account also has proxy files under `conf.d/userdata/.../dunkiqsc/`. After restore, `api` and `admin` should proxy to `127.0.0.1:8000` exactly once. Then:

   ```bash
   /usr/local/cpanel/scripts/rebuildhttpdconf
   /usr/local/cpanel/scripts/restartsrv_httpd
   ```

5. Restore Hermes only if you still want that agent data:

   ```bash
   tar -C /home -xzf home-hermes.tar.gz
   ```

6. Check the restore against the manifest:

   ```bash
   bash ops/vps-migration/verify-restore.sh /path/to/MANIFEST.txt
   ```

   This must pass before any DNS edit. It checks every domain, the three MySQL post tables, every SQLite table, both upload trees (83,791 and 82,692 files on Dec 5, 2026), the 59 media files, the `.env` file, `legal@`, and `http://127.0.0.1:8000/health`.

7. On your own computer, point only these names at the **new** IP in `/etc/hosts` and click through them:

   - `https://api.dunkdigest.com/health` returns `"database":"connected"`
   - `https://admin.dunkdigest.com/` loads the admin app
   - a WordPress page on the restored account still opens (old content; do not publish this over the live site)

8. In DNS, change **only** `api.dunkdigest.com` and `admin.dunkdigest.com` to the new IP. Leave `dunkdigest.com`, `www.dunkdigest.com`, and `spursreport.com` on their current hosts.

9. Watch the API for a day. Then cancel the old VPS. Until then, both copies exist and the old one can still be packed again.

## Read-only check

`inventory.sh` prints the same manifest without writing an archive. Run it on the old server any time to see whether counts have moved since the last pack. The API keeps inserting drafts, so a later inventory will not match an older manifest row-for-row; the manifest stored next to the archive is the one `verify-restore.sh` uses.
