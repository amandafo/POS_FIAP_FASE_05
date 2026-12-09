#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh"
repo="${SOLIDARY_GIT_SSH_URL:-git@github.com:amandafo/POS_FIAP_FASE_05.git}"
publish() {
  k apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: $1
  namespace: argocd
spec:
  project: default
  source:
    repoURL: $repo
    targetRevision: main
    path: $2
  destination:
    server: https://kubernetes.default.svc
    namespace: observability
  syncPolicy:
    automated: {enabled: true, prune: true, selfHeal: true}
    retry: {limit: 5}
EOF
}
publish solidarytech-telemetry gitops/observability
if [[ $ROLE == primary ]]; then
  if [[ ! -s $STATE_DIR/grafana-password ]]; then openssl rand -base64 24 >"$STATE_DIR/grafana-password"; fi
  printf %s "$(cat "$STATE_DIR/grafana-password")" | k -n observability create secret generic solidary-grafana \
    --from-file=password=/dev/stdin --dry-run=client -o yaml | k apply -f - >/dev/null
  publish solidarytech-monitoring gitops/monitoring
fi
