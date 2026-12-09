#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh"
repo="${SOLIDARY_GIT_SSH_URL:-git@github.com:amandafo/POS_FIAP_FASE_05.git}"
k apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: solidarytech-telemetry
  namespace: argocd
spec:
  project: default
  source:
    repoURL: $repo
    targetRevision: main
    path: gitops/observability
  destination:
    server: https://kubernetes.default.svc
    namespace: observability
  syncPolicy:
    automated: {prune: true, selfHeal: true}
    retry: {limit: 5}
EOF
if [[ $ROLE == primary ]]; then
k apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: solidarytech-monitoring
  namespace: argocd
spec:
  project: default
  sources:
    - repoURL: https://prometheus-community.github.io/helm-charts
      chart: kube-prometheus-stack
      targetRevision: "93.3.1"
      helm:
        releaseName: monitoring
        valueFiles: [\$values/gitops/monitoring/prometheus-values.yaml]
    - repoURL: $repo
      targetRevision: main
      ref: values
  destination:
    server: https://kubernetes.default.svc
    namespace: observability
  syncPolicy:
    syncOptions: [ServerSideApply=true]
    automated: {prune: true, selfHeal: true}
    retry: {limit: 5}
EOF
fi
