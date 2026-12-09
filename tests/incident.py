#!/usr/bin/env python3
import argparse
import datetime as dt
import json
import os
import time
import urllib.request
import uuid
from pathlib import Path

from http_client import eventually, request

parser = argparse.ArgumentParser()
parser.add_argument("--base", default="http://127.0.0.1:38082")
parser.add_argument("--prometheus", default="http://127.0.0.1:39090")
parser.add_argument("--ngo-id", required=True, type=int)
parser.add_argument("--out", required=True, type=Path)
args = parser.parse_args()
error_headers = {"X-Solidary-Drill": os.environ["SOLIDARY_CHAOS_TOKEN"], "X-Solidary-Mode": "error"}
data = {"ngo_id": args.ngo_id, "amount": 2.15, "donor_name": "Ensaio de incidente"}

def now():
    return dt.datetime.now(dt.timezone.utc)


def alert():
    with urllib.request.urlopen(args.prometheus + "/api/v1/alerts", timeout=5) as res:
        records = json.load(res)["data"]["alerts"]
    return next((x for x in records if x["labels"]["alertname"] == "SolidaryDonationErrorBudgetBurn"), {})


assert alert().get("state") != "firing", "Um incidente anterior ainda está aberto"
request(args.base, "/donations", 201, data, uuid.uuid4().hex)
started = now()
firing = None
count = 0
while (now() - started).total_seconds() < 125:
    request(args.base, "/donations", 503, data, uuid.uuid4().hex, error_headers)
    count += 1
    record = alert()
    if record.get("state") == "firing":
        firing = now()
        break
    time.sleep(2)
assert firing is not None, "O Prometheus não registrou o alerta em Firing"
recovered, headers = request(args.base, "/donations", 201, data, uuid.uuid4().hex)
recovered_at = now()
result = {
    "status": "PASS", "failures_injected": count, "started_at": started.isoformat(),
    "firing_at": firing.isoformat(), "recovered_at": recovered_at.isoformat(),
    "detection_seconds": (firing - started).total_seconds(),
    "recovery_seconds": (recovered_at - started).total_seconds(),
    "recovered_donation_id": recovered["id"], "trace_id": headers.get("X-Trace-ID"),
    "alert": record,
}
args.out.write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result), flush=True)
eventually(lambda: not alert().get("state"), attempts=425)
result["resolved_at"] = now().isoformat()
args.out.write_text(json.dumps(result, indent=2) + "\n")
print("Alerta encerrado.")
