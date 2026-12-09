#!/usr/bin/env bash
source "$(dirname "$0")/cluster.sh"
export TF_DATA_DIR="$STATE_DIR/tf-tags-$ROLE"
tf() { terraform -chdir=infra/tags "$@"; }
tf init -input=false -no-color -plugin-dir="$STATE_DIR/plugins"
tf plan -input=false -no-color -state="$STATE_DIR/tags-$ROLE.tfstate" \
  -var="region=$REGION" -var="role=$ROLE" -out="$STATE_DIR/tags-$ROLE.tfplan"
tf apply -input=false -no-color "$STATE_DIR/tags-$ROLE.tfplan"
