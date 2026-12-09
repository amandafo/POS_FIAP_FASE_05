#!/usr/bin/env python3
import argparse
import datetime
import json
import urllib.parse
import urllib.request
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--prometheus", default="http://127.0.0.1:39090")
parser.add_argument("--window", choices=["5m", "10m", "15m", "30m"], default="5m")
parser.add_argument("--out", type=Path)
args = parser.parse_args()


def collect(expression):
    query = urllib.parse.urlencode({"query": expression})
    with urllib.request.urlopen(args.prometheus + "/api/v1/query?" + query, timeout=10) as response:
        body = json.load(response)
    assert body["status"] == "success"
    return [{"labels": row["metric"], "value": float(row["value"][1])} for row in body["data"]["result"]]


selector = 'namespace="solidarytech",container=~"ngo-service|donation-service|volunteer-service"'
results = {name: collect(expr) for name, expr in {
    "sli_success": "solidary:donation_sli_success:30d",
    "sli_under_500ms": "solidary:donation_sli_latency:30d",
    "burn_rate": "(1 - solidary:donation_sli_success:5m) / 0.001",
    "cpu_p95_cores":
        f'quantile_over_time(0.95, (max by(container) (rate(container_cpu_usage_seconds_total{{{selector}}}[1m])))[{args.window}:15s])',
    "memory_p95_bytes":
        f'quantile_over_time(0.95, (max by(container) (container_memory_working_set_bytes{{{selector}}}))[{args.window}:15s])',
}.items()}
results["captured_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
results["window"] = args.window
encoded = json.dumps(results, indent=2) + "\n"
if args.out:
    args.out.write_text(encoded, encoding="utf-8")
print(encoded, end="")
if not all(results[key] for key in ["sli_success","sli_under_500ms","cpu_p95_cores","memory_p95_bytes"]):
    raise SystemExit("Dados insuficientes de Prometheus nesta janela.")
