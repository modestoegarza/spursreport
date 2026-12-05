# Inventory snapshot, Dec 5, 2026 (5:07 PM ET)

Read-only check of `server1.dunkdigest.com` (`203.161.61.73`). No passwords or file contents.

- Ubuntu 24.04.4 LTS, cPanel 138.0
- Disk: 49 GB used, 191 GB free
- API service: active
- Git checkout of `/var/www/dunkdigest`: `4eb31f5`, 18 commits ahead of `origin/main` and 1 behind
- `.env` present, 651 bytes, keys only: `WP_URL`, `WP_USERNAME`, `WP_APP_PASSWORD`, `GEMINI_API_KEY`, `PREPOST_API_KEY`, `GEMINI_DAILY_LIMIT`, `PREPOST_DAILY_LIMIT`, `DAILY_ARTICLE_LIMIT`, `DRAFT_MODE`, `RUN_SCHEDULER`, `SCHEDULER_INTERVAL_MINUTES`, `FEED_TIMEOUT`, `DATABASE_URL`, `LOG_LEVEL`, `LOG_FILE`, `HOST`, `PORT`, `DEBUG`, `ADMIN_USERNAME`, `ADMIN_PASSWORD`, `DASHBOARD_SECRET_KEY`

## Domains on the account

- api.dunkdigest.com
- admin.dunkdigest.com
- dunkdigest.com
- demo.spursreport.com
- spursreport.com
- spursreportcom.dunkdigest.com

## Databases

| Database | Tables | Size | Rows checked |
| --- | ---: | ---: | --- |
| dunkiqsc_dunkdigest | 73 | 108 MB | `wpme_posts` 9,076 |
| dunkiqsc_despco24569 | 70 | 106 MB | `wpme_posts` 9,064 |
| dunkiqsc_wp328 | 25 | 3 MB | `wpb1_posts` 31 |

Published WordPress posts in the two large databases are 1,920 each, last modified 2024-11-22. The live site at dunkdigest.com had 1,932 posts, newest dated 2026-11-23, and is not served from this VPS.

## API database (SQLite)

| Table | Rows |
| --- | ---: |
| articles | 1,244 |
| drafts | 482 |
| feed_checks | 403,818 |
| feed_sources | 17 |
| game_results | 390 |
| ai_usage | 93 |
| logs | 3 |
| settings | 1 |

File size at inventory time: 41,664,512 bytes. The scheduler keeps writing it, so the packed snapshot is the copy to verify.

## Files that have to move

| Path | Bytes | Files |
| --- | ---: | ---: |
| /home/dunkiqsc | 13,249,999,641 | |
| uploads on dunkdigest.com docroot | 3,929,940,397 | 83,791 |
| uploads on demo.spursreport.com | 3,811,940,938 | 82,692 |
| mail | 2,248,810 | 4 in legal@ |
| softaculous backups | 4,015,771,667 | |
| /var/www/dunkdigest | 5,119,483,007 | media: 59 |
| /home/hermes | 7,374,877,255 | |

`feed_checks` grew by 16 rows during this session (403,802 to 403,818), which is the scheduler doing its job. That is why the manifest stored beside the archive, not this page, is what the restore check compares.
