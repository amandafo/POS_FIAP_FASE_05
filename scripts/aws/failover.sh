#!/usr/bin/env bash
source "$(dirname "$0")/environment.sh"
standby_db=solidarytech-standby
started=$(date -u +%FT%TZ)
case "${1:-}" in
  "") bash scripts/aws/traffic-mode.sh primary inactive ;;
  --primary-isolated) echo 'Isolamento de escrita do primário confirmado pelo operador.' ;;
  *) echo 'Use --primary-isolated apenas após isolar as escritas da região principal.' >&2; exit 2 ;;
esac
fenced=$(date -u +%FT%TZ)
method=${TF_VAR_dr_method:-backup}
if [[ $method == backup ]]; then
  bash scripts/aws/restore.sh
  bash scripts/aws/traffic-mode.sh standby active
  printf '{"method":"backup","exercise_started":"%s","primary_fenced":"%s","secondary_ready":"%s"}\n' \
    "$started" "$fenced" "$(date -u +%FT%TZ)" | tee "$STATE_DIR/failover.json"
  exit 0
fi
source_arn=$(aws rds describe-db-instances --region "$SECONDARY_REGION" --db-instance-identifier "$standby_db" \
  --query 'DBInstances[0].ReadReplicaSourceDBInstanceIdentifier' --output text)
[[ $source_arn == "arn:aws:rds:$PRIMARY_REGION:$ACCOUNT:db:solidarytech-primary" ]] \
  || { echo 'A origem da réplica não corresponde à instância primária deste ambiente.' >&2; exit 1; }
aws rds promote-read-replica --region "$SECONDARY_REGION" --db-instance-identifier "$standby_db" \
  --backup-retention-period 1 --query 'DBInstance.DBInstanceStatus' --output text
touch "$STATE_DIR/standby.promoted"
for attempt in {1..120}; do
  read -r status source_arn < <(aws rds describe-db-instances --region "$SECONDARY_REGION" \
    --db-instance-identifier "$standby_db" \
    --query 'DBInstances[0].[DBInstanceStatus,ReadReplicaSourceDBInstanceIdentifier]' --output text)
  if [[ $status == available && $source_arn == None ]]; then
    bash scripts/aws/traffic-mode.sh standby active
    printf '{"exercise_started":"%s","primary_fenced":"%s","secondary_ready":"%s"}\n' \
      "$started" "$fenced" "$(date -u +%FT%TZ)" | tee "$STATE_DIR/failover.json"
    exit 0
  fi
  sleep 10
done
echo 'A promoção ainda não foi verificada na janela de espera.' >&2
exit 1
