#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh"
offset=38000
[[ $ROLE == primary ]] || offset=38100
for pair in ngo:8081 donation:8082 volunteer:8083; do
  port=${pair#*:}
  local_port=$((offset+port-8000))
  name=${pair%:*}-service
  marker="$STATE_DIR/port-$ROLE-$name.pid"
  if [[ -s $marker ]]; then
    old=$(cat "$marker")
    if [[ $old =~ ^[0-9]+$ ]] && ps -p "$old" -o args= | grep -Fq "port-forward svc/$name $local_port:"; then
      kill "$old"
    fi
  fi
  nohup kubectl --context "$CONTEXT" -n solidarytech port-forward "svc/$name" "$local_port:$port" \
    --address 127.0.0.1 >"$STATE_DIR/port-$ROLE-$name.log" 2>&1 </dev/null &
  echo $! >"$marker"
  printf '%s http://127.0.0.1:%s\n' "$name" "$local_port"
done
