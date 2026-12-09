#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sha=$(git rev-parse "${SOLIDARY_RELEASE_SHA:-HEAD}^{commit}")
cache=${TRIVY_CACHE_DIR:-"$HOME/.cache/solidarytech-trivy"}
mkdir -p "$cache"
cache=$(realpath "$cache")
scratch=$(mktemp -d)
trap 'find "$scratch" -depth -type f -delete; find "$scratch" -depth -type d -empty -delete' EXIT
git archive "$sha" ngo-service donation-service volunteer-service | tar -x -C "$scratch"
for service in ngo-service donation-service volunteer-service; do
  docker build --pull -t "solidarytech-verify/$service:$sha" "$scratch/$service"
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v "$cache:/root/.cache/trivy" aquasec/trivy:0.76.2 image \
    --scanners vuln --severity CRITICAL --exit-code 1 "solidarytech-verify/$service:$sha"
  docker tag "solidarytech-verify/$service:$sha" "solidarytech-verified/$service:$sha"
done
