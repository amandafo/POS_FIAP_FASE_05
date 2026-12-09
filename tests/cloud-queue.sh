#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/../scripts/aws/environment.sh"
role=${1:?Informe primary ou standby}
case "$role" in
  primary) region=$PRIMARY_REGION ;;
  standby) region=$SECONDARY_REGION ;;
  *) exit 2 ;;
esac
id=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["event_id"])' "${2:?Informe o resultado JSON do E2E}")
queue=$(aws sqs get-queue-url --region "$region" --queue-name "solidarytech-$role-donations" --query QueueUrl --output text)
for attempt in {1..12}; do
  messages=$(aws sqs receive-message --region "$region" --queue-url "$queue" --wait-time-seconds 3 \
    --max-number-of-messages 10 --message-attribute-names All --visibility-timeout 5 --output json)
  if printf '%s' "$messages" | python3 -c '
import json,sys
raw=sys.stdin.read()
for msg in json.loads(raw or "{}").get("Messages",[]):
    body=json.loads(msg["Body"])
    if body["event_id"]==sys.argv[1]:
        attr=msg.get("MessageAttributes",{})
        data={"status":"PASS","event_id":body["event_id"],"type":body["type"],"traceparent":attr.get("traceparent",{}).get("StringValue")}
        print(json.dumps(data))
        sys.exit(0)
sys.exit(1)' "$id"; then exit 0; fi
done
echo "O evento de validação não foi recebido na fila regional." >&2
exit 1
