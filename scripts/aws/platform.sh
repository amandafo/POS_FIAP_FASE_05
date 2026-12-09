#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh"
key="$STATE_DIR/github-deploy-key"
[[ -s $key ]] || { echo 'A chave de deploy SSH de leitura do repositório deve estar no diretório externo.' >&2; exit 1; }
repo="${SOLIDARY_GIT_SSH_URL:-git@github.com:amandafo/POS_FIAP_FASE_05.git}"
k wait nodes --all --for=condition=Ready --timeout=400s
desired=$(aws eks describe-nodegroup --region "$REGION" --cluster-name "$CLUSTER" \
  --nodegroup-name "$CLUSTER-nodes" --query nodegroup.scalingConfig.desiredSize --output text)
# A single worker offers no node redundancy for two DNS replicas.
if [[ $desired == 1 ]]; then
  k -n kube-system scale deployment/coredns --replicas=1
  k -n kube-system rollout status deployment/coredns --timeout=120s
fi
helm --kube-context "$CONTEXT" upgrade --install argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm --version 10.18.0 \
  -n argocd --create-namespace -f gitops/argocd/values.yaml --wait --timeout 9m
k -n argocd create secret generic solidarytech-git --from-literal=type=git --from-literal=url="$repo" \
  --from-file=sshPrivateKey="$key" --dry-run=client -o json \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); d["metadata"]["labels"]={"argocd.argoproj.io/secret-type":"repository"}; json.dump(d,sys.stdout)' \
  | k apply -f - >/dev/null
for ns in solidarytech observability; do
  k create namespace "$ns" --dry-run=client -o yaml | k apply -f - >/dev/null
done
k apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: solidarytech-workloads
  namespace: argocd
spec:
  project: default
  source:
    repoURL: $repo
    targetRevision: gitops-live
    path: $ROLE
  destination:
    server: https://kubernetes.default.svc
    namespace: solidarytech
  syncPolicy:
    automated: {prune: true, selfHeal: true}
    retry: {limit: 5}
EOF
k apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: solidarytech-backup
  namespace: argocd
spec:
  project: default
  source:
    repoURL: $repo
    targetRevision: main
    path: gitops/backup
  destination:
    server: https://kubernetes.default.svc
    namespace: solidarytech
  syncPolicy:
    automated: {prune: true, selfHeal: true}
EOF
bash scripts/aws/observability.sh "$ROLE"
