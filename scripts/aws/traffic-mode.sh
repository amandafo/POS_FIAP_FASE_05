#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh"
traffic=${2:?Informe active ou inactive}
case "$traffic" in
  active) count=1 ;;
  inactive) count=0 ;;
  *) exit 2 ;;
esac
repo="$STATE_DIR/release"
[[ -d "$repo/.git" ]]
git -C "$repo" pull --ff-only origin gitops-live
file="$repo/$ROLE/resources.yaml"
[[ -s $file ]]
sed -i -E "s/^  replicas: [0-9]+$/  replicas: $count/" "$file"
[[ $(grep -c "^  replicas: $count$" "$file") == 3 ]]
git -C "$repo" add "$ROLE/resources.yaml"
if ! git -C "$repo" diff --cached --quiet; then
  git -C "$repo" commit -m "Define região $ROLE como $traffic"
  git -C "$repo" push origin HEAD:refs/heads/gitops-live
fi
revision=$(git -C "$repo" rev-parse HEAD)
for attempt in {1..55}; do
  k -n argocd annotate application solidarytech-workloads argocd.argoproj.io/refresh=hard --overwrite >/dev/null
  actual=$(k -n argocd get application solidarytech-workloads -o 'jsonpath={.status.sync.status} {.status.sync.revision}')
  if [[ $actual == "Synced $revision" ]]; then
    if [[ $count == 0 ]]; then
      for service in ngo-service donation-service volunteer-service; do
        if [[ -n $(k -n solidarytech get pods -l "app.kubernetes.io/name=$service" -o name) ]]; then
          k -n solidarytech wait --for=delete pods -l "app.kubernetes.io/name=$service" --timeout=120s
        fi
      done
    else
      for service in ngo-service donation-service volunteer-service; do
        k -n solidarytech rollout status "deployment/$service" --timeout=240s
      done
    fi
    exit 0
  fi
  sleep 7
done
echo 'O Argo CD não confirmou a revisão desejada.' >&2
exit 1
