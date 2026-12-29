#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
seed=${1:-seed.sql}

compose() {
  docker compose -f compose.yaml "$@"
}
trap 'compose down --volumes --rmi local --timeout 1 >/dev/null 2>&1' EXIT

compose up --build --detach --wait --quiet-pull
if [[ "$seed" == *.dump ]]; then
  compose exec -T postgres pg_restore --username=music --exit-on-error --dbname=music <"$seed"
else
  compose exec -T postgres psql --username=music --quiet --set=ON_ERROR_STOP=1 music <"$seed"
fi
compose exec -T runner /platform/deploy/backup/test/cases.sh
