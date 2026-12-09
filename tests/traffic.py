#!/usr/bin/env python3
import argparse
import os
import statistics
import time
import uuid

from http_client import request

parser = argparse.ArgumentParser()
parser.add_argument("--base", default="http://127.0.0.1:28082")
parser.add_argument("--ngo-id", required=True, type=int)
parser.add_argument("--seconds", type=int, default=120)
parser.add_argument("--interval", type=float, default=0.35)
parser.add_argument("--mode", choices=["normal", "slow", "error"], default="normal")
args = parser.parse_args()
headers = {}
if args.mode != "normal":
    headers = {"X-Solidary-Drill": os.environ["SOLIDARY_CHAOS_TOKEN"], "X-Solidary-Mode": args.mode}
deadline = time.monotonic() + args.seconds
durations = []
while time.monotonic() < deadline:
    before = time.monotonic()
    request(
        args.base, "/donations", 503 if args.mode == "error" else 201,
        {"ngo_id": args.ngo_id, "amount": 2.25, "donor_name": "Carga fictícia"},
        uuid.uuid4().hex, headers,
    )
    durations.append((time.monotonic() - before) * 1000)
    time.sleep(args.interval)
print(f"modo={args.mode} amostras={len(durations)} mediana_ms={statistics.median(durations):.1f}")
