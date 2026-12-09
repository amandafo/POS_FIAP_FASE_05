import json
import time
import urllib.error
import urllib.request


def request(base, path, expected, payload=None, key=None, extra_headers=None):
    data = None if payload is None else json.dumps(payload).encode()
    headers = {"Content-Type": "application/json"}
    if extra_headers:
        headers.update(extra_headers)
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
