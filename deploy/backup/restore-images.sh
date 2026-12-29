#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "restoring images failed: $*" >&2
  exit 1
}

: "${IMAGE_BUCKET:?}"
if [[ ! "${1:-}" =~ ^([0-9]{4})([0-9]{2})([0-9]{2})T([0-9]{2})([0-9]{2})([0-9]{2})Z$ ]]; then
  echo "usage: restore-images.sh TIME, as in the name of the backup, such as 20270131T073000Z" >&2
  exit 2
fi
m=("${BASH_REMATCH[@]}")
since="${m[1]}-${m[2]}-${m[3]}T${m[4]}:${m[5]}:${m[6]}"

deleted=$(aws s3api list-object-versions --bucket "$IMAGE_BUCKET" --prefix images/ \
  --query 'DeleteMarkers[?IsLatest].[LastModified, Key]' --output text) || fail "listing"

count=0
while read -r time key; do
  [[ "$key" == images/* && ! "$time" < "$since" ]] || continue
  version=$(aws s3api list-object-versions --bucket "$IMAGE_BUCKET" --prefix "$key" \
    --query "sort_by(Versions[?Key=='$key'], &LastModified)[-1].VersionId" --output text) || fail "listing $key"
  [[ -n "$version" && "$version" != None ]] || fail "$key has no version left"
  aws s3api copy-object --bucket "$IMAGE_BUCKET" --key "$key" \
    --copy-source "$IMAGE_BUCKET/$key?versionId=$version" >/dev/null || fail "$key"
  count=$((count + 1))
done <<<"$deleted"

echo "brought back $count images deleted since $1"
