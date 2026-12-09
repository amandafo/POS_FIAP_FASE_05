#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh"
offset=38000
[[ $ROLE == primary ]] || offset=38100
forward() {
  local namespace=$1 name=$2 local_port=$3 port=$4 marker old
  marker="$STATE_DIR/port-$ROLE-$name.pid"
  if [[ -s $marker ]]; then
    old=$(cat "$marker")
    if [[ $old =~ ^[0-9]+$ ]] && ps -p "$old" -o args= | grep -Fq "port-forward svc/$name $local_port:"; then
      kill "$old"
    fi
  fi
  nohup kubectl --context "$CONTEXT" -n "$namespace" port-forward "svc/$name" "$local_port:$port" \
    --address 127.0.0.1 >"$STATE_DIR/port-$ROLE-$name.log" 2>&1 </dev/null &
  echo $! >"$marker"
  printf '%s http://127.0.0.1:%s\n' "$name" "$local_port"
}
for pair in ngo:8081 donation:8082 volunteer:8083; do
  port=${pair#*:}
  forward solidarytech "${pair%:*}-service" "$((offset+port-8000))" "$port"
done
if [[ $ROLE == primary ]]; then
  forward argocd argocd-server 38080 80
  forward observability monitoring-grafana 33000 80
  forward observability monitoring-kube-prometheus-prometheus 39090 9090
  forward observability monitoring-kube-prometheus-alertmanager 39093 9093
  forward observability solidary-loki 33100 3100
fi
