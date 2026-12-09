#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$ROOT"
export PATH="$HOME/.local/bin:$PATH"
export AWS_PAGER=""
export AWS_CLI_AUTO_PROMPT=off
STATE_DIR=${SOLIDARY_RUN_DIR:-"$(dirname "$ROOT")/.fase_05-local"}
mkdir -p "$STATE_DIR"
STATE_DIR=$(realpath "$STATE_DIR")
umask 077
AWS_ENV_FILE=${SOLIDARY_AWS_ENV_FILE:-"$STATE_DIR/aws.env"}
if [[ -f "$AWS_ENV_FILE" ]]; then
  source "$AWS_ENV_FILE"
fi
PRIMARY_REGION=${SOLIDARY_PRIMARY_REGION:-us-east-1}
SECONDARY_REGION=${SOLIDARY_SECONDARY_REGION:-us-west-2}
: "${SOLIDARY_AWS_ACCOUNT_ID:?Configure o ID esperado da conta AWS}"
ACCOUNT=$(aws sts get-caller-identity --region "$SECONDARY_REGION" --query Account --output text)
if [[ $ACCOUNT != "$SOLIDARY_AWS_ACCOUNT_ID" ]]; then
  printf 'Conta AWS inesperada. Operação cancelada.\n' >&2
  exit 1
fi
export TF_IN_AUTOMATION=1
export TF_VAR_account_id="$ACCOUNT"
export TF_VAR_secondary_region="$SECONDARY_REGION"
export KUBECONFIG="$STATE_DIR/kubeconfig"
