#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh" primary
bucket="solidarytech-dr-$ACCOUNT-$SECONDARY_REGION"
common=(--bucket "$bucket" --expected-bucket-owner "$ACCOUNT" --region "$SECONDARY_REGION")
if ! aws s3api head-bucket "${common[@]}" 2>/dev/null; then
  aws s3api create-bucket --bucket "$bucket" --region "$SECONDARY_REGION" \
    --create-bucket-configuration "LocationConstraint=$SECONDARY_REGION" >/dev/null
fi
aws s3api put-public-access-block "${common[@]}" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-tagging "${common[@]}" \
  --tagging 'TagSet=[{Key=Project,Value=SolidaryTech},{Key=Environment,Value=Production},{Key=CostCenter,Value=NGO-Core}]'
aws s3api put-bucket-lifecycle-configuration "${common[@]}" \
  --lifecycle-configuration '{"Rules":[{"ID":"SolidaryTech-DR-expiration","Status":"Enabled","Filter":{"Prefix":"checkpoints/"},"Expiration":{"Days":7},"AbortIncompleteMultipartUpload":{"DaysAfterInitiation":1}}]}'
k -n solidarytech rollout status deployment/solidary-pgtools --timeout=240s
exec 9>"$STATE_DIR/backup.lock"
flock 9
scratch=$(mktemp -d "$STATE_DIR/.backup-XXXXXX")
trap 'rm -f "$scratch"/ngo.dump "$scratch"/donation.dump "$scratch"/manifest.json; rmdir "$scratch"' EXIT

checkpoint() {
  local marker captured db bytes
  marker="$(date -u +%Y%m%dT%H%M%SZ)-$(openssl rand -hex 4)"
  captured=$(date -u +%FT%TZ)
  for db in ngo donation; do
    k -n solidarytech exec deployment/solidary-pgtools -- sh -ec '
      case "$1" in ngo) url=$NGO_DATABASE_URL;; donation) url=$DONATION_DATABASE_URL;; *) exit 2;; esac
      exec pg_dump --dbname="$url" --format=custom --no-owner --no-acl
    ' sh "$db" > "$scratch/$db.dump"
    bytes=$(wc -c < "$scratch/$db.dump")
    [[ $bytes -gt 100 ]]
    aws s3api put-object "${common[@]}" --server-side-encryption AES256 \
      --key "checkpoints/$marker/$db.dump" --body "$scratch/$db.dump" >/dev/null
  done
  python3 - "$scratch" "$marker" "$captured" <<'PY'
import hashlib
import json
import sys
from pathlib import Path

root, marker, created = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
data = {"version": 1, "checkpoint": marker, "started_at": created, "archives": {}}
for db in ("ngo", "donation"):
    item = root / (db + ".dump")
    with item.open("rb") as handle:
        digest = hashlib.file_digest(handle, "sha256").hexdigest()
    data["archives"][db] = {"key": f"checkpoints/{marker}/{db}.dump", "sha256": digest, "bytes": item.stat().st_size}
(root / "manifest.json").write_text(json.dumps(data) + "\n")
PY
  aws s3api put-object "${common[@]}" --server-side-encryption AES256 \
    --key checkpoints/latest.json --body "$scratch/manifest.json" >/dev/null
  cat "$scratch/manifest.json"
}
if [[ ${1:-} == --watch ]]; then
  while true; do
    started=$SECONDS
    checkpoint
    elapsed=$((SECONDS-started))
    (( elapsed >= 180 )) || sleep "$((180-elapsed))"
  done
else
  checkpoint
fi
