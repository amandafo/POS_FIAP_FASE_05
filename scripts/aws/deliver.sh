#!/usr/bin/env bash
source "$(dirname "$0")/environment.sh"
role=${1:?Informe primary ou standby}
sha=$(git rev-parse "${SOLIDARY_RELEASE_SHA:-HEAD}^{commit}")
export SOLIDARY_RELEASE_SHA=$sha
python3 scripts/aws/check-ci.py "$sha"
bash scripts/verify-release.sh
bash scripts/aws/release.sh "$role"
