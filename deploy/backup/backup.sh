#!/usr/bin/env bash
set -euo pipefail
umask 077

fail() {
  echo "backup failed: $*" >&2
  exit 1
}

: "${BACKUP_BUCKET:?}"
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

exec 9>"${BACKUP_LOCK:-/run/lock/music-backup.lock}"
flock -n 9 || fail "another backup is running"

work=$(mktemp -d) || fail "no temporary folder"
trap 'rm -rf "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

key="database/music-$(date -u +%Y%m%dT%H%M%SZ).dump"
dump="$work/music.dump"

docker compose exec -T postgres \
  pg_dump --username=music --no-password --format=custom --lock-wait-timeout=60s music \
  </dev/null >"$dump" || fail "pg_dump"

docker compose exec -T postgres pg_restore --file=/dev/null <"$dump" || fail "the dump cannot be read"

aws s3api put-object --bucket "$BACKUP_BUCKET" --key "$key" --body "$dump" \
  --checksum-algorithm SHA256 >/dev/null || fail "upload"

aws cloudwatch put-metric-data --namespace MusicPlatform \
  --metric-name BackupSucceeded --value 1 --unit Count || fail "uploaded $key, but could not report it"

echo "backed up $(wc -c <"$dump" | tr -d ' ') bytes to s3://$BACKUP_BUCKET/$key"
