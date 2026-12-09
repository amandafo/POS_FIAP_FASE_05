#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh"
tf() { TF_DATA_DIR="$STATE_DIR/tf-$1" terraform -chdir=infra/aws output "${@:2}"; }
host=$(tf "$ROLE" -raw database_host)
queue=$(tf "$ROLE" -raw queue_url)
credentials=$(tf primary -json db_credentials)
ngo_password=$(printf '%s' "$credentials" | python3 -c 'import json,sys;print(json.load(sys.stdin)["ngo"])')
donation_password=$(printf '%s' "$credentials" | python3 -c 'import json,sys;print(json.load(sys.stdin)["donation"])')
admin_password=$(printf '%s' "$credentials" | python3 -c 'import json,sys;print(json.load(sys.stdin)["admin"])')
scratch=$(mktemp -d "$STATE_DIR/.runtime-XXXXXX")
trap 'rm -f "$scratch"/*; rmdir "$scratch"' EXIT
for integration_file in "$STATE_DIR/integrations.env"; do
  if [[ -s $integration_file ]]; then source "$integration_file"; fi
done
if [[ -n ${NEW_RELIC_LICENSE_KEY:-} ]]; then
  printf 'NEW_RELIC_LICENSE_KEY=%s\n' "$NEW_RELIC_LICENSE_KEY" > "$scratch/new-relic"
else
  printf 'NEW_RELIC_LICENSE_KEY=\n' > "$scratch/new-relic"
fi
k -n observability create secret generic solidary-otel-integrations --from-env-file="$scratch/new-relic" \
  --dry-run=client -o yaml | k apply -f - >/dev/null
printf 'PAGERDUTY_ROUTING_KEY=%s\nDISCORD_WEBHOOK_URL=%s\n' "${PAGERDUTY_ROUTING_KEY:-}" "${DISCORD_WEBHOOK_URL:-}" >"$scratch/incident"
k -n observability create secret generic solidary-incident-integrations --from-env-file="$scratch/incident" \
  --dry-run=client -o yaml | k apply -f - >/dev/null
if [[ ! -s $STATE_DIR/rds-ca.pem ]]; then
  curl -fsSL https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem -o "$STATE_DIR/rds-ca.pem"
fi
k -n solidarytech create configmap rds-ca --from-file=global-bundle.pem="$STATE_DIR/rds-ca.pem" \
  --dry-run=client -o yaml | k apply -f - >/dev/null
tls='sslmode=verify-full&sslrootcert=/etc/rds-ca/global-bundle.pem'
printf 'DATABASE_URL=postgres://ngo_app:%s@%s:5432/ngo_db?%s\n' "$ngo_password" "$host" "$tls" >"$scratch/ngo-service"
printf 'DATABASE_URL=postgres://donation_app:%s@%s:5432/donation_db?%s\nAWS_SQS_URL=%s\n' "$donation_password" "$host" "$tls" "$queue" >"$scratch/donation-service"
if [[ -n ${SOLIDARY_CHAOS_TOKEN:-} ]]; then
  printf 'SOLIDARY_CHAOS_TOKEN=%s\n' "$SOLIDARY_CHAOS_TOKEN" >>"$scratch/donation-service"
fi
printf 'AWS_DYNAMODB_TABLE=SolidaryTechVolunteers\n' >"$scratch/volunteer-service"
for service in donation-service volunteer-service; do
  printf 'AWS_REGION=%s\nAWS_ACCESS_KEY_ID=%s\nAWS_SECRET_ACCESS_KEY=%s\nAWS_SESSION_TOKEN=%s\n' \
    "$REGION" "$AWS_ACCESS_KEY_ID" "$AWS_SECRET_ACCESS_KEY" "$AWS_SESSION_TOKEN" >>"$scratch/$service"
done
for service in ngo-service donation-service volunteer-service; do
  k -n solidarytech create secret generic "$service" --from-env-file="$scratch/$service" --dry-run=client -o yaml \
    | k apply -f - >/dev/null
done
if [[ $ROLE == primary && ${2:-} == init ]]; then
  printf 'PGHOST=%s\nPGPASSWORD=%s\nPGUSER=solidary_admin\nPGDATABASE=postgres\nPGSSLMODE=verify-full\nPGSSLROOTCERT=/etc/rds-ca/global-bundle.pem\nNGO_PASSWORD=%s\nDONATION_PASSWORD=%s\n' \
    "$host" "$admin_password" "$ngo_password" "$donation_password" > "$scratch/db-init"
  k -n solidarytech create secret generic solidary-db-init --from-env-file="$scratch/db-init" --dry-run=client -o yaml | k apply -f - >/dev/null
  k -n solidarytech create configmap solidary-db-init --from-file=ngos.sql=ngo-service/db/init.sql \
    --from-file=donations.sql=donation-service/db/init.sql --from-file=initialize.sh=scripts/aws/db-init.sh \
    --dry-run=client -o yaml | k apply -f - >/dev/null
  k -n solidarytech delete job solidary-db-init --ignore-not-found >/dev/null
  k apply -f gitops/bootstrap/db-job.yaml
  k -n solidarytech wait job/solidary-db-init --for=condition=Complete --timeout=360s
  k -n solidarytech delete secret solidary-db-init >/dev/null
fi
printf 'Configuração do ambiente %s aplicada.\n' "$ROLE"
