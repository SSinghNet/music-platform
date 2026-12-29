#!/usr/bin/env bash
set -uo pipefail
cd /platform/deploy/backup || exit 1

failed=0
check() {
  if "${@:2}"; then
    echo "ok    $1"
  else
    echo "FAIL  $1"
    failed=1
  fi
}

compose() { docker compose "$@"; }
sql() { compose exec -T postgres psql -U music -qtAX -v ON_ERROR_STOP=1 "$@"; }
objects() { find /s3/backups/database -name '*.dump' 2>/dev/null | wc -l; }
left_behind() { find /work /tiny -mindepth 1; }
fails() { [[ "$1" -ne 0 ]]; }
metrics() { cat /tmp/metrics 2>/dev/null | wc -l; }
fingerprint() { sql music <test/fingerprint.sql; }
schema() { compose exec -T postgres pg_dump -U music --schema-only music </dev/null | grep -vE '^\\(un)?restrict '; }
databases() { sql postgres -c "SELECT datname FROM pg_database ORDER BY 1" </dev/null; }
same() { [[ "$1" == "$2" ]]; }
start_metrics() {
  python3 test/metrics.py &
  metrics_pid=$!
  sleep 1
}

refused() {
  local name=$1 expected=$2 before_objects before_metrics output status
  shift 2
  before_objects=$(objects) before_metrics=$(metrics)
  output=$("$@" 2>&1)
  status=$?
  check "$name: fails" fails "$status"
  check "$name: says why" grep -q -- "$expected" <<<"$output"
  [[ $(tail -n 1 <<<"$output") == *"$expected"* ]] || echo "      $(tail -n 1 <<<"$output")"
  check "$name: nothing left behind" same "$(left_behind)" ""
  if [[ -z "${UPLOADS:-}" ]]; then
    check "$name: nothing uploaded" same "$(objects)" "$before_objects"
  fi
  check "$name: no success reported" same "$(metrics)" "$before_metrics"
}

aws s3api create-bucket --bucket backups >/dev/null
aws s3api create-bucket --bucket pictures >/dev/null
aws s3api put-bucket-versioning --bucket pictures --versioning-configuration Status=Enabled
start_metrics

original=$(fingerprint)
original_schema=$(schema)
echo "$(wc -l <<<"$original") facts about the database compared, $(tail -n 1 <<<"$original")"

SECONDS=0
check "backup" ./backup.sh
echo "      took ${SECONDS}s"
check "backup: one file" same "$(objects)" 1
check "backup: success reported" same "$(metrics)" 1
check "backup: right metric" grep -q BackupSucceeded /tmp/metrics
check "backup: nothing left behind" same "$(left_behind)" ""

refused "restore over data" "already has" ./restore.sh latest
check "restore over data: unchanged" same "$(fingerprint)" "$original"

sql music -c "CREATE TABLE added_later (id integer)" </dev/null
SECONDS=0
check "restore with --replace" ./restore.sh --replace latest
echo "      took ${SECONDS}s"
check "restore with --replace: same rows and sequences" same "$(fingerprint)" "$original"
check "restore with --replace: same schema" same "$(schema)" "$original_schema"
old=$(databases | grep music_before)
check "restore with --replace: old database kept" same "$(sql "$old" -c "SELECT count(*) FROM added_later" </dev/null)" 0

sql postgres -c "DROP DATABASE $old" -c "DROP DATABASE music" -c "CREATE DATABASE music" </dev/null
check "restore into an empty database" ./restore.sh latest
check "restore into an empty database: same rows and sequences" same "$(fingerprint)" "$original"
check "restore into an empty database: same schema" same "$(schema)" "$original_schema"
check "restore into an empty database: no extra databases" same "$(databases | grep -c music)" 1

key=$(aws s3api list-objects-v2 --bucket backups --query 'Contents[0].Key' --output text)
aws s3api get-object --bucket backups --key "$key" /tmp/good.dump >/dev/null
size=$(stat -c %s /tmp/good.dump)
cp /tmp/good.dump /tmp/damaged.dump
printf 'damaged-damaged-damaged-damaged' | dd of=/tmp/damaged.dump bs=1 seek=$((size * 3 / 4)) conv=notrunc 2>/dev/null
head -c $((size / 2)) /tmp/good.dump >/tmp/short.dump
refused "restore of a damaged backup" "cannot be read" ./restore.sh --replace /tmp/damaged.dump
refused "restore of half a backup" "cannot be read" ./restore.sh --replace /tmp/short.dump
refused "restore of a missing backup" "download" ./restore.sh --replace database/none.dump
check "bad restores: unchanged" same "$(fingerprint)" "$original"
check "bad restores: no extra databases" same "$(databases | grep -c music)" 1

sql music -c "SELECT pg_sleep(20)" </dev/null >/dev/null &
sleep 2
refused "restore while in use" "Stop music-central" ./restore.sh --replace latest
sql postgres -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = 'music'" </dev/null >/dev/null
wait %2 2>/dev/null

mkdir -p /tmp/shim
printf '#!/bin/bash\nif [[ "$*" == *pg_dump* ]]; then %s "$@" | head -c 5000; else exec %s "$@"; fi\n' "$(command -v docker)" "$(command -v docker)" >/tmp/shim/docker
chmod +x /tmp/shim/docker
refused "backup cut short" "cannot be read" env PATH="/tmp/shim:$PATH" ./backup.sh

hba=$(sql postgres -c "SHOW hba_file" </dev/null)
compose exec -T postgres sh -c "cp $hba $hba.bak && sed 's/trust\$/scram-sha-256/' $hba.bak >$hba"
compose exec -T postgres kill -HUP 1
sleep 1
refused "database refuses the password" "pg_dump" ./backup.sh
compose exec -T postgres sh -c "cat $hba.bak >$hba"
compose exec -T postgres kill -HUP 1
sleep 1

refused "wrong S3 key" "upload" env AWS_SECRET_ACCESS_KEY=wrong ./backup.sh
refused "S3 not reachable" "upload" env AWS_ENDPOINT_URL_S3=http://127.0.0.1:1 ./backup.sh
refused "missing bucket" "upload" env BACKUP_BUCKET=missing ./backup.sh
refused "full disk" "pg_dump" env TMPDIR=/tiny ./backup.sh
refused "read-only temporary folder" "no temporary folder" env TMPDIR=/platform ./backup.sh
UPLOADS=allowed refused "success cannot be reported" "could not report" env AWS_ENDPOINT_URL_CLOUDWATCH=http://127.0.0.1:1 ./backup.sh

sql music -c "CREATE TABLE large AS SELECT n, (SELECT string_agg(md5(random()::text || n || m), '') FROM generate_series(1, 300) m) body FROM generate_series(1, 25000) n" </dev/null

wait_for_dump() {
  for _ in $(seq 200); do
    size=$(cat /work/*/music.dump 2>/dev/null | wc -c)
    [[ $size -gt 1000000 ]] && break
    sleep 0.1
  done
  echo "      dump had $size bytes"
}

./backup.sh >/tmp/first 2>&1 &
first=$!
wait_for_dump
output=$(./backup.sh 2>&1)
check "second backup at the same time: refused" same "$output" "backup failed: another backup is running"
wait $first
check "second backup at the same time: first one finishes" same $? 0

before=$(objects)
./backup.sh >/tmp/stopped 2>&1 &
stopped=$!
wait_for_dump
kill -TERM $stopped
wait $stopped
check "backup told to stop: fails" same $? 143
check "backup told to stop: nothing left behind" same "$(left_behind)" ""
check "backup told to stop: nothing uploaded" same "$(objects)" "$before"

(wait_for_dump >/tmp/killed_at; compose kill postgres >/dev/null 2>&1) &
killer=$!
refused "database killed during the dump" "pg_dump" ./backup.sh
wait $killer
cat /tmp/killed_at
compose start --wait postgres >/dev/null 2>&1
sql music -c "DROP TABLE large" </dev/null
check "after the crash: same rows and sequences" same "$(fingerprint)" "$original"
check "after the failures: backup works again" ./backup.sh

echo old >/tmp/old
echo new >/tmp/new
aws s3api put-object --bucket pictures --key images/before.jpg --body /tmp/old --content-type image/jpeg >/dev/null
aws s3api put-object --bucket pictures --key images/kept.jpg --body /tmp/old >/dev/null
aws s3api put-object --bucket pictures --key images/after.jpg --body /tmp/new --content-type image/jpeg >/dev/null
aws s3api delete-object --bucket pictures --key images/before.jpg >/dev/null
sleep 2
time=$(date -u +%Y%m%dT%H%M%SZ)
sleep 1
aws s3api delete-object --bucket pictures --key images/after.jpg >/dev/null
check "restore images" ./restore-images.sh "$time"
type=$(aws s3api get-object --bucket pictures --key images/after.jpg /tmp/back --query ContentType --output text)
check "restore images: same file" cmp /tmp/new /tmp/back
check "restore images: same type" same "$type" image/jpeg
check "restore images: earlier deletion stays" same "$(aws s3api list-objects-v2 --bucket pictures --query 'length(Contents)')" 2

kill $metrics_pid
[[ $failed == 0 ]] && echo "all passed"
exit $failed
