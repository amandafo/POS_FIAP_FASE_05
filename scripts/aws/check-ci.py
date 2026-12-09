#!/usr/bin/env python3
import json
import os
import subprocess
import sys
import urllib.request

sha = sys.argv[1]
host = "github.com"
repo = os.getenv("SOLIDARY_GITHUB_REPO", "amandafo/POS_FIAP_FASE_05")
environment = {**os.environ, "GIT_TERMINAL_PROMPT": "0", "GCM_INTERACTIVE": "never"}
credential = subprocess.run(
    ["git", "credential", "fill"],
    input=f"protocol=https\nhost={host}\n\n",
    text=True,
    capture_output=True,
    check=True,
    env=environment,
)
token = dict(line.split("=", 1) for line in credential.stdout.splitlines() if "=" in line)["password"]
url = f"https://api.github.com/repos/{repo}/actions/workflows/ci.yml/runs?head_sha={sha}&status=success&per_page=1"
request = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json"})
with urllib.request.urlopen(request, timeout=10) as response:
    runs = json.load(response)["workflow_runs"]
if not runs or runs[0]["head_sha"] != sha or runs[0]["conclusion"] != "success":
    print("O commit ainda não tem CI aprovado no GitHub.", file=sys.stderr)
    sys.exit(1)
print(f"CI aprovado para {sha[:12]}: {runs[0]['html_url']}")
