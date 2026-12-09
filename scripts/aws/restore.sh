#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh" standby
bucket="solidarytech-dr-$ACCOUNT-$SECONDARY_REGION"
common=(--bucket "$bucket" --expected-bucket-owner "$ACCOUNT" --region "$SECONDARY_REGION")
scratch=$(mktemp -d "$STATE_DIR/.restore-XXXXXX")
trap 'rm -f "$scratch"/ngo.dump "$scratch"/donation.dump "$scratch"/manifest.json; rmdir "$scratch"' EXIT
aws s3api get-object "${common[@]}" --key checkpoints/latest.json "$scratch/manifest.json" >/dev/null
for db in ngo donation; do
  read -r key hash < <(python3 - "$scratch/manifest.json" "$db" <<'PY'
import json
import re
import sys
from pathlib import Path

p = json.loads(Path(sys.argv[1]).read_text())
db = sys.argv[2]
marker = p["checkpoint"]
assert p["version"] == 1 and re.fullmatch(r"[0-9]{8}T[0-9]{6}Z-[a-f0-9]{8}", marker)
archive = p["archives"][db]
assert archive["key"] == f"checkpoints/{marker}/{db}.dump"
assert re.fullmatch(r"[a-f0-9]{64}", archive["sha256"])
print(archive["key"], archive["sha256"])
PY
)
  aws s3api get-object "${common[@]}" --key "$key" "$scratch/$db.dump" >/dev/null
  printf '%s  %s\n' "$hash" "$scratch/$db.dump" | sha256sum -c >/dev/null
done
k -n solidarytech rollout status deployment/solidary-pgtools --timeout=240s
for db in ngo donation; do
  k -n solidarytech exec -i deployment/solidary-pgtools -- sh -ec '
    case "$1" in ngo) url=$NGO_DATABASE_URL;; donation) url=$DONATION_DATABASE_URL;; *) exit 2;; esac
    exec pg_restore --dbname="$url" --clean --if-exists --single-transaction --exit-on-error --no-owner --no-acl
  ' sh "$db" < "$scratch/$db.dump"
done
cp "$scratch/manifest.json" "$STATE_DIR/restored-checkpoint.json"
printf 'Checkpoint íntegro restaurado no PostgreSQL de us-west-2.\n'
