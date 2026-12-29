#!/usr/bin/env bash
set -euo pipefail
umask 077

usage() {
  echo "usage: restore.sh [--replace] latest | database/NAME.dump | /path/to/file.dump" >&2
  exit 2
}

fail() {
  echo "restore failed: $*" >&2
  exit 1
}

replace=false
if [[ "${1:-}" == --replace ]]; then
  replace=true
  shift
fi
[[ $# -eq 1 ]] || usage
source=$1
case "$source" in
  latest | database/*) : "${BACKUP_BUCKET:?}" ;;
  /*) [[ -r "$source" ]] || fail "$source cannot be read" ;;
  *) usage ;;
esac

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

postgres() {
  docker compose exec -T postgres "$@"
}

query() {
  postgres psql --username=music --no-password --no-psqlrc --quiet --tuples-only --no-align \
    --set=ON_ERROR_STOP=1 --dbname="$1" --command="$2" </dev/null
}

stamp=$(date -u +%Y%m%d%H%M%S)
restored="music_restored_$stamp"
previous="music_before_$stamp"
created=false
work=$(mktemp -d) || fail "no temporary folder"

clean_up() {
  rm -rf "$work"
  if $created; then
    query postgres "DROP DATABASE IF EXISTS $restored WITH (FORCE)" || true
  fi
}
trap clean_up EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

tables=$(query music "SELECT count(*) FROM pg_tables WHERE schemaname NOT IN ('pg_catalog', 'information_schema')") ||
  fail "the database cannot be reached"
if [[ "$tables" != 0 ]] && ! $replace; then
  fail "the database already has $tables tables. Use --replace to put the backup in its place"
fi

in_use=$(query postgres "SELECT count(*) FROM pg_stat_activity WHERE datname = 'music' AND backend_type = 'client backend'")
[[ "$in_use" == 0 ]] || fail "$in_use connections use the database. Stop music-central first"

if [[ "$source" == latest ]]; then
  source=$(aws s3api list-objects-v2 --bucket "$BACKUP_BUCKET" --prefix database/ \
    --query 'Contents[].[Key]' --output text | grep '\.dump$' | LC_ALL=C sort | tail -n 1) ||
    fail "no backup found"
fi
if [[ "$source" == /* ]]; then
  dump=$source
else
  dump="$work/music.dump"
  aws s3api get-object --bucket "$BACKUP_BUCKET" --key "$source" --checksum-mode ENABLED "$dump" >/dev/null ||
    fail "download of $source"
fi

postgres pg_restore --file=/dev/null <"$dump" || fail "the backup cannot be read"

created=true
query postgres "CREATE DATABASE $restored TEMPLATE template0"
postgres pg_restore --username=music --no-password --exit-on-error --single-transaction \
  --dbname="$restored" <"$dump" || fail "pg_restore. The database was not changed"
query "$restored" "ANALYZE"

query postgres "BEGIN; ALTER DATABASE music RENAME TO $previous; ALTER DATABASE $restored RENAME TO music; COMMIT" ||
  fail "the databases could not be swapped. The database was not changed"
created=false

echo "restored $source"
if [[ "$tables" == 0 ]]; then
  query postgres "DROP DATABASE $previous"
else
  echo "the old database is kept as $previous"
fi
