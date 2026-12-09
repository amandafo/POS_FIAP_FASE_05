#!/usr/bin/env python3
import argparse
import datetime as dt
import json
import subprocess
from pathlib import Path

from http_client import eventually, request


def timestamp():
    return dt.datetime.now(dt.timezone.utc)


parse = argparse.ArgumentParser()
parse.add_argument("--report", type=Path, required=True)
parse.add_argument("--primary", default="http://127.0.0.1:38082")
parse.add_argument("--secondary", default="http://127.0.0.1:38182")
parse.add_argument("--ngo-id", type=int, required=True)
parse.add_argument("--checkpoint", action="store_true", help="Gera um checkpoint controlado antes de simular a perda da região.")
args = parse.parse_args()
run_id = timestamp().strftime("%Y%m%dT%H%M%S")
payload = {"ngo_id": args.ngo_id, "amount": 15.75, "donor_name": "Teste de recuperação"}
confirmed = {}
keys = {}
for serial in range(3):
    key = f"dr-{run_id}-{serial}"
    result, _ = request(args.primary, "/donations", 201, payload, key)
    confirmed[result["id"]] = timestamp()
    keys[result["id"]] = key
if args.checkpoint:
    subprocess.run(["bash", "scripts/aws/backup.sh"], check=True)
start = timestamp()
subprocess.run(["bash", "scripts/aws/failover.sh"], check=True)
subprocess.run(["bash", "scripts/aws/open.sh", "standby"], check=True)
new, _ = eventually(lambda: request(args.secondary, "/donations", 201, payload, f"dr-{run_id}-after"))
end = timestamp()
listed, _ = request(args.secondary, "/donations", 200)
assert new["id"] in {item["id"] for item in listed}
args.report.parent.mkdir(parents=True, exist_ok=True)
queue_fixture = args.report.with_name("dr-event.json")
queue_fixture.write_text(json.dumps({"event_id": f"donation-{new['id']}-created"}))
subprocess.run(["bash", "tests/cloud-queue.sh", "standby", str(queue_fixture)], check=True)

recoverable = {row["id"] for row in listed} & set(confirmed)
lost = set(confirmed) - recoverable
for id_ in recoverable:
    repeat, headers = request(args.secondary, "/donations", 201, payload, keys[id_])
    assert repeat["id"] == id_ and headers.get("Idempotent-Replayed") == "true"

rto = (end - start).total_seconds()
if not lost:
    rpo = 0
elif recoverable:
    rpo = (start - max(confirmed[id_] for id_ in recoverable)).total_seconds()
else:
    rpo = None
result = {
    "test": "regional-failover",
    "status": "PASS" if rto <= 1800 and rpo is not None and rpo <= 300 else "FAIL",
    "started_at": start.isoformat(),
    "restored_at": end.isoformat(),
    "rto_seconds": round(rto, 2),
    "rpo_seconds": None if rpo is None else round(rpo, 2),
    "recovered_ids": sorted(recoverable),
    "missing_ids": sorted(lost),
    "post_failover_donation_id": new["id"],
}
args.report.write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result))
raise SystemExit(result["status"] != "PASS")
