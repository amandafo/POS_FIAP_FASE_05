import hashlib
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.request import Request, urlopen


def post(url, data):
    request = Request(url, json.dumps(data).encode(), {"Content-Type": "application/json"})
    with urlopen(request, timeout=6) as response:
        return 200 <= response.status < 300


def notify(alert):
    status = alert["status"]
    labels = alert["labels"]
    if labels.get("service") != "donation-service" or status not in ("firing", "resolved"):
        return
    fingerprint = hashlib.sha256(
        ("solidarytech:" + alert["fingerprint"]).encode()
    ).hexdigest()[:40]
    summary = "SolidaryTech | " + alert["annotations"]["summary"]
    runbook = "https://github.com/amandafo/POS_FIAP_FASE_05/blob/main/docs/ITSM.md"
    if routing_key := os.getenv("PAGERDUTY_ROUTING_KEY"):
        event = {
            "routing_key": routing_key,
            "event_action": "trigger" if status == "firing" else "resolve",
            "dedup_key": fingerprint,
        }
        if status == "firing":
            event["payload"] = {
                "summary": summary,
                "source": "solidarytech/donation-service",
                "severity": "critical",
                "custom_details": {"runbook": runbook},
            }
        if not post("https://events.pagerduty.com/v2/enqueue", event):
            raise RuntimeError("PagerDuty did not accept the event")
    if webhook := os.getenv("DISCORD_WEBHOOK_URL"):
        if not post(webhook, {"content": f"[{status.upper()}] {summary}\n{runbook}", "allowed_mentions": {"parse": []}}):
            raise RuntimeError("Discord did not accept the message")
    print(json.dumps({"status": status, "event": fingerprint}), flush=True)


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200 if self.path == "/health" else 404)
        self.end_headers()

    def do_POST(self):
        if self.path != "/alerts":
            self.send_response(404)
            self.end_headers()
            return
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= 262144:
                raise ValueError("invalid payload length")
            data = json.loads(self.rfile.read(size))
            for alert in data["alerts"]:
                notify(alert)
            status = 200
        except (KeyError, TypeError, ValueError):
            status = 400
        except (OSError, RuntimeError):
            status = 503
        self.send_response(status)
        self.end_headers()


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
