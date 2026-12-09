#!/usr/bin/env bash
source "$(dirname "$0")/environment.sh"
role=${1:?Informe primary ou standby}
traffic=${2:-}
case "$role" in
  primary) region=$PRIMARY_REGION; active=${traffic:-active} ;;
  standby) region=$SECONDARY_REGION; active=${traffic:-inactive} ;;
  *) echo 'Região lógica inválida.' >&2; exit 2 ;;
esac
[[ $active == active || $active == inactive ]] || exit 2
services=(ngo-service donation-service volunteer-service)
sha=$(git rev-parse "${SOLIDARY_RELEASE_SHA:-HEAD}^{commit}")
manifest_sha=$(git rev-parse "${SOLIDARY_MANIFEST_SHA:-$sha}^{commit}")
[[ $sha =~ ^[a-f0-9]{40}$ && $manifest_sha =~ ^[a-f0-9]{40}$ ]]
git diff --exit-code "$sha" "$manifest_sha" -- "${services[@]}" >/dev/null \
  || { echo 'Mudanças em serviços requerem novo build e scan.' >&2; exit 1; }
outside="$STATE_DIR/release"
mkdir -p "$outside"
scratch=$(mktemp -d "$STATE_DIR/.release-XXXXXX")
trap 'find "$scratch" -depth -type f -delete; find "$scratch" -depth -type d -empty -delete' EXIT
git archive "$manifest_sha" gitops/base | tar -x -C "$scratch"
repos=$(TF_DATA_DIR="$STATE_DIR/tf-$role" terraform -chdir=infra/aws output -json registry)
registry="$ACCOUNT.dkr.ecr.$region.amazonaws.com"
export DOCKER_CONFIG="$scratch"
aws ecr get-login-password --region "$region" | docker login --username AWS --password-stdin "$registry" >/dev/null
for service in "${services[@]}"; do
  repository=$(printf '%s' "$repos" | python3 -c 'import json,sys;print(json.load(sys.stdin)["solidarytech/"+sys.argv[1]])' "$service")
  digest=$(aws ecr describe-images --region "$region" --repository-name "solidarytech/$service" \
    --image-ids imageTag="$sha" --query 'imageDetails[0].imageDigest' --output text 2>"$scratch/ecr-error" || true)
  if [[ $digest != sha256:* ]]; then
    if [[ -s $scratch/ecr-error ]] && ! grep -q 'ImageNotFoundException' "$scratch/ecr-error"; then
      cat "$scratch/ecr-error" >&2
      exit 1
    fi
    image_id=$(docker image inspect "solidarytech-verified/$service:$sha" --format '{{.Id}}') \
      || { echo 'Execute a etapa de build e verificação para o commit atual.' >&2; exit 1; }
    docker tag "$image_id" "$repository:$sha"
    docker push "$repository:$sha"
    digest=$(aws ecr describe-images --region "$region" --repository-name "solidarytech/$service" \
      --image-ids imageTag="$sha" --query 'imageDetails[0].imageDigest' --output text)
  fi
  [[ $digest =~ ^sha256:[a-f0-9]{64}$ ]]
  printf '%s=%s@%s\n' "$service" "$repository" "$digest" >>"$scratch/images"
done
if [[ ! -d "$outside/.git" ]]; then
  git init -q -b gitops-live "$outside"
  git -C "$outside" remote add origin "$(git remote get-url origin)"
  git -C "$outside" config user.name "$(git config user.name)"
  git -C "$outside" config user.email "$(git config user.email)"
  if helper=$(git config --local credential.helper); then
    git -C "$outside" config credential.helper "$helper"
  fi
  if username=$(git config --local credential.https://github.com.username); then
    git -C "$outside" config credential.https://github.com.username "$username"
  fi
fi
cd "$outside"
if git ls-remote --exit-code --heads origin gitops-live >/dev/null; then
  git fetch origin gitops-live
  if git rev-parse --verify HEAD >/dev/null 2>&1; then
    git merge --ff-only FETCH_HEAD
  else
    git reset --hard FETCH_HEAD
  fi
else
  status=$?
  [[ $status == 2 ]] || exit "$status"
fi
mkdir -p "$role"
kubectl kustomize "$scratch/gitops/base" | python3 -c '
import re,sys
from pathlib import Path
images=dict(line.split("=",1) for line in Path(sys.argv[1]).read_text().splitlines())
source=sys.stdin.read()
for service,image in images.items():
    source,count=re.subn(r"image: solidarytech/"+service+r":candidate", "image: "+image, source)
    assert count==1, service
replicas="0" if sys.argv[2]=="inactive" else "1"
source=re.sub(r"(?m)^  replicas: 1$", "  replicas: "+replicas,source)
print(source,end="")
' "$scratch/images" "$active" > "$role/resources.yaml"
git add "$role/resources.yaml"
if ! git diff --cached --quiet; then
  git commit -m "Publica SolidaryTech $role ($active) imagens ${sha:0:12} e manifests ${manifest_sha:0:12}"
fi
git push origin HEAD:refs/heads/gitops-live
