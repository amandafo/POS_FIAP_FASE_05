#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -z $(git status --porcelain) ]] || { echo 'Commit as mudanças antes do build da entrega.' >&2; exit 1; }
sha=$(git rev-parse HEAD)
scratch=$(mktemp -d)
trap 'find "$scratch" -depth -type f -delete; find "$scratch" -depth -type d -empty -delete' EXIT
git archive "$sha" ngo-service donation-service volunteer-service | tar -x -C "$scratch"
for service in ngo-service donation-service volunteer-service; do
  docker build --pull -t "solidarytech-verify/$service:$sha" "$scratch/$service"
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.76.2 image \
    --scanners vuln --severity CRITICAL --exit-code 1 "solidarytech-verify/$service:$sha"
  docker tag "solidarytech-verify/$service:$sha" "solidarytech-verified/$service:$sha"
done
