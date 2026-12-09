#!/usr/bin/env bash
source "$(dirname "$0")/environment.sh"
role=${1:?Use primary ou standby}
action=${2:-plan}
case "$role" in
  primary) region=$PRIMARY_REGION ;;
  standby) region=$SECONDARY_REGION ;;
  *) echo 'Região lógica inválida.' >&2; exit 2 ;;
esac

export TF_PLUGIN_CACHE_DIR="$STATE_DIR/plugins"
mkdir -p "$TF_PLUGIN_CACHE_DIR"
aws_tf() { TF_DATA_DIR="$STATE_DIR/tf-$role" terraform -chdir="$ROOT/infra/aws" "$@"; }
bucket="solidarytech-state-$ACCOUNT-$PRIMARY_REGION"

if [[ $action == bootstrap ]]; then
  if ! aws s3api head-bucket --bucket "$bucket" --expected-bucket-owner "$ACCOUNT" 2>/dev/null; then
    params=()
    if [[ $PRIMARY_REGION != us-east-1 ]]; then params+=(--create-bucket-configuration "LocationConstraint=$PRIMARY_REGION"); fi
    aws s3api create-bucket --bucket "$bucket" --region "$PRIMARY_REGION" "${params[@]}" >/dev/null
  fi
  aws s3api put-public-access-block --bucket "$bucket" --expected-bucket-owner "$ACCOUNT" --region "$PRIMARY_REGION" \
    --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
  aws s3api put-bucket-versioning --bucket "$bucket" --expected-bucket-owner "$ACCOUNT" --region "$PRIMARY_REGION" \
    --versioning-configuration Status=Enabled
  aws s3api put-bucket-encryption --bucket "$bucket" --expected-bucket-owner "$ACCOUNT" --region "$PRIMARY_REGION" \
    --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
  aws s3api put-bucket-tagging --bucket "$bucket" --expected-bucket-owner "$ACCOUNT" --region "$PRIMARY_REGION" \
    --tagging 'TagSet=[{Key=Project,Value=SolidaryTech},{Key=Environment,Value=Production},{Key=CostCenter,Value=NGO-Core}]'
  exit
fi
cat >"$STATE_DIR/backend-$role.hcl" <<EOF
bucket       = "$bucket"
key          = "fase-05/$role/terraform.tfstate"
region       = "$PRIMARY_REGION"
encrypt      = true
use_lockfile = true
EOF
aws_tf init -input=false -no-color -backend-config="$STATE_DIR/backend-$role.hcl"
if [[ $action == output ]]; then
  shift 2
  aws_tf output "$@"
  exit
fi
if [[ $action == apply ]]; then
  aws_tf apply -input=false -no-color "$STATE_DIR/$role.tfplan"
  exit
fi
vars=(-var="region=$region" -var="role=$role")
if [[ $role == standby ]]; then
  source_db=$(aws rds describe-db-instances --region "$PRIMARY_REGION" --db-instance-identifier solidarytech-primary --query "DBInstances[0].DBInstanceArn" --output text)
  [[ $source_db == "arn:aws:rds:$PRIMARY_REGION:$ACCOUNT:db:solidarytech-primary" ]]
  vars+=(-var="source_db_arn=$source_db")
  if [[ -f "$STATE_DIR/standby.promoted" ]]; then
    vars+=(-var=promoted=true)
  fi
fi
case "$action" in
  plan) aws_tf plan -input=false -no-color "${vars[@]}" -out="$STATE_DIR/$role.tfplan" ;;
  destroy-plan) aws_tf plan -destroy -input=false -no-color "${vars[@]}" -out="$STATE_DIR/$role.tfplan" ;;
  *) echo 'Ações: bootstrap, plan, apply, output, destroy-plan.' >&2; exit 2 ;;
esac
