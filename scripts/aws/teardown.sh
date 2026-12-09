#!/usr/bin/env bash
source "$(dirname "$0")/environment.sh"
# Escopo fixo nos nomes e nos dois estados do laboratório SolidaryTech.
git config --get remote.origin.url | grep -Fq '/POS_FIAP_FASE_05.git'
for role in standby primary; do
  if [[ $role == primary ]]; then region=$PRIMARY_REGION; else region=$SECONDARY_REGION; fi
  command=(aws ecr --region "$region")
  for service in ngo-service donation-service volunteer-service; do
    repo="solidarytech/$service"
    if ! "${command[@]}" describe-repositories --repository-names "$repo" >"$STATE_DIR/ecr-$role-$service.json" 2>"$STATE_DIR/ecr-error"; then
      if grep -q RepositoryNotFoundException "$STATE_DIR/ecr-error"; then continue; fi
      cat "$STATE_DIR/ecr-error" >&2
      exit 1
    fi
    python3 - "$STATE_DIR/ecr-$role-$service.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))["repositories"][0]
assert d["repositoryName"].startswith("solidarytech/"), d["repositoryName"]
PY
    tags=$("${command[@]}" list-tags-for-resource --resource-arn "arn:aws:ecr:$region:$ACCOUNT:repository/$repo" \
      --query 'tags[?Key==`Project`].Value' --output text)
    [[ $tags == SolidaryTech ]]
    while true; do
      image_ids=$("${command[@]}" list-images --repository-name "$repo" --no-paginate --query 'imageIds[:100]' --output json)
      [[ $(printf '%s' "$image_ids" | python3 -c 'import json,sys;print(len(json.load(sys.stdin)))') -gt 0 ]] || break
      result=$("${command[@]}" batch-delete-image --repository-name "$repo" --image-ids "$image_ids")
      printf '%s' "$result" | python3 -c 'import json,sys;d=json.load(sys.stdin);assert d.get("imageIds") and not d.get("failures"),d.get("failures")'
    done
  done
  bash scripts/aws/infra.sh "$role" destroy-plan
  TF_DATA_DIR="$STATE_DIR/tf-$role" terraform -chdir=infra/aws show -json "$STATE_DIR/$role-destroy.tfplan" \
    | python3 -c 'import json,sys;p=json.load(sys.stdin);actions=[c["change"]["actions"] for c in p.get("resource_changes",[]) if c["mode"]=="managed"];assert all(a in (["delete"],["no-op"]) for a in actions);print("Exclusões verificadas",sum(a==["delete"] for a in actions))'
  bash scripts/aws/infra.sh "$role" destroy-apply
done
for region in "$PRIMARY_REGION" "$SECONDARY_REGION"; do
  echo "Região $region"
  aws eks list-clusters --region "$region" --query 'clusters[?starts_with(@,`solidarytech-`)]' --output table
  aws ec2 describe-nat-gateways --region "$region" --filter 'Name=tag:Project,Values=SolidaryTech' \
    --query 'NatGateways[?State!=`deleted`].{State:State}' --output table
  aws rds describe-db-instances --region "$region" --query 'DBInstances[?starts_with(DBInstanceIdentifier,`solidarytech-`)].DBInstanceIdentifier' --output table
done
rm -f "$STATE_DIR/standby.promoted"
echo 'O bucket versionado de estado fica disponível para a próxima janela.'
