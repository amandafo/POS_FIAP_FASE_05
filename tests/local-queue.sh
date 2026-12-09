#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"
export PATH="$HOME/.local/bin:$PATH"
export AWS_ACCESS_KEY_ID=local AWS_SECRET_ACCESS_KEY=local AWS_DEFAULT_REGION=us-east-1 AWS_EC2_METADATA_DISABLED=true AWS_PAGER=""
unset AWS_SESSION_TOKEN AWS_SECURITY_TOKEN
e2e=${1:?Informe o arquivo JSON do teste E2E}
id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["event_id"])' "$e2e")
endpoint=http://127.0.0.1:29324
queue="$endpoint/000000000000/solidarytech-donations"
for i in {1..10}; do
  if aws sqs receive-message --endpoint-url "$endpoint" --queue-url "$queue" \
    --wait-time-seconds 2 --max-number-of-messages 10 --visibility-timeout 3 --output json \
    | python3 -c 'import json,sys; messages=json.load(sys.stdin) or {}; sys.exit(not any(json.loads(msg["Body"])["event_id"]==sys.argv[1] for msg in messages.get("Messages",[])))' "$id"; then
    printf 'PASS: %s recebido no SQS local\n' "$id"
    exit 0
  fi
done
echo "Evento $id não encontrado na fila" >&2
exit 1
