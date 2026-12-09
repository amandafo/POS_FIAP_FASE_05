#!/usr/bin/env python3
import argparse
import datetime
import json
import time
import urllib.request

parser = argparse.ArgumentParser()
parser.add_argument("--endpoint", required=True)
parser.add_argument("--seconds", default=300, type=int)
args = parser.parse_args()
end = time.monotonic() + args.seconds
while time.monotonic() < end:
    started = time.monotonic()
    try:
        with urllib.request.urlopen(args.endpoint + "/ready", timeout=5) as response:
            status = response.status
    except OSError:
        status = 0
    print(json.dumps({
        "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "status": status,
        "ready": status == 200,
        "probe_ms": round((time.monotonic() - started) * 1000, 2),
    }), flush=True)
    time.sleep(2)
