#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"
result=$(mktemp)
cleanup() {
  docker compose start sqs >/dev/null 2>&1 || true
  rm -f "$result"
}
trap cleanup EXIT
docker compose stop sqs
python3 tests/e2e.py >"$result"
id=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["event_id"])' "$result")
for attempt in {1..15}; do
  before=$(docker compose exec -T postgres psql -U solidary_admin -d donation_db -tA \
    -c "SELECT attempts FROM donation_outbox WHERE event_id='$id' AND sent_at IS NULL")
  if [[ $before =~ ^[1-9][0-9]*$ ]]; then break; fi
  sleep 1
done
[[ $before =~ ^[1-9][0-9]*$ ]]
printf 'PASS: a doação foi confirmada e o evento ficou pendente durante a falha.\n'
docker compose start sqs
bash tests/local-queue.sh "$result"
