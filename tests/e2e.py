#!/usr/bin/env python3
import argparse
import json
import time
import urllib.error
import urllib.request
import uuid


def request(base, path, expected, payload=None, key=None):
    data = None if payload is None else json.dumps(payload).encode()
    headers = {"Content-Type": "application/json"}
    if key:
        headers["Idempotency-Key"] = key
    req = urllib.request.Request(base + path, data, headers)
    try:
        res = urllib.request.urlopen(req, timeout=12)
    except urllib.error.HTTPError as error:
        res = error
    with res:
        body = res.read()
        assert res.status == expected, (path, expected, res.status, body)
        return json.loads(body), res.headers


def eventually(check, attempts=30):
    for _ in range(attempts):
        try:
            result = check()
            if result:
                return result
        except (OSError, AssertionError):
            pass
        time.sleep(1)
    raise AssertionError("Condição não atingida dentro da janela de teste")


parser = argparse.ArgumentParser()
parser.add_argument("--ngo", default="http://127.0.0.1:28081")
parser.add_argument("--donation", default="http://127.0.0.1:28082")
parser.add_argument("--volunteer", default="http://127.0.0.1:28083")
args = parser.parse_args()
for base in (args.ngo, args.donation, args.volunteer):
    eventually(lambda: request(base, "/ready", 200)[0]["status"] == "ready")
key = uuid.uuid4().hex
ngo, _ = request(args.ngo, "/ngos", 201, {
    "name": "ONG de teste", "email": f"{key}@example.invalid", "city": "São Paulo", "cause": "Educação",
})
assert any(row["id"] == ngo["id"] for row in request(args.ngo, "/ngos", 200)[0])
volunteer, _ = request(args.volunteer, "/volunteers", 201, {
    "name": "Voluntária de teste", "email": f"{key}@example.invalid", "ngo_id": ngo["id"],
})
eventually(lambda: any(
    entry["volunteer_id"] == volunteer["volunteer_id"]
    for entry in request(args.volunteer, f"/volunteers/{ngo['id']}", 200)[0]
))
payload = {"ngo_id": ngo["id"], "amount": 15.50, "donor_name": "Doadora de teste"}
donation, headers = request(args.donation, "/donations", 201, payload, key)
assert donation["status"] == "APPROVED"
repeat, retry_headers = request(args.donation, "/donations", 201, payload, key)
assert repeat["id"] == donation["id"] and retry_headers["Idempotent-Replayed"] == "true"
request(args.donation, "/donations", 409, {**payload, "amount": 16}, key)
request(args.donation, "/donations", 400, {**payload, "amount": 0})
rows, _ = request(args.donation, "/donations", 200)
assert sum(row["id"] == donation["id"] for row in rows) == 1
print(json.dumps({
    "status": "PASS", "ngo_id": ngo["id"], "donation_id": donation["id"],
    "event_id": f"donation-{donation['id']}-created",
    "volunteer_id": volunteer["volunteer_id"], "trace_id": headers.get("X-Trace-ID"),
}))
