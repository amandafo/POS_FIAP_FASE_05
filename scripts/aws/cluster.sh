#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/environment.sh"
ROLE=${1:?Informe primary ou standby}
case "$ROLE" in
  primary) REGION=$PRIMARY_REGION ;;
  standby) REGION=$SECONDARY_REGION ;;
  *) echo 'Região lógica inválida.' >&2; exit 2 ;;
esac
CLUSTER="solidarytech-$ROLE"
CONTEXT="$CLUSTER"
if ! kubectl config get-contexts -o name 2>/dev/null | grep -Fxq "$CONTEXT"; then
  aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER" --alias "$CONTEXT" >/dev/null
fi
actual=$(kubectl --context "$CONTEXT" config view --minify -o 'jsonpath={.contexts[0].context.cluster}')
[[ $actual == "arn:aws:eks:$REGION:$ACCOUNT:cluster/$CLUSTER" ]] || { echo 'Contexto inesperado' >&2; exit 1; }
k() { kubectl --context "$CONTEXT" "$@"; }
