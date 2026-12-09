#!/usr/bin/env bash
source "$(dirname "$0")/environment.sh"
aws iam get-role --role-name LabRole --query Role.RoleName --output text
for region in "$PRIMARY_REGION" "$SECONDARY_REGION"; do
  printf '\nRegião %s\n' "$region"
  aws ec2 describe-availability-zones --region "$region" --filters Name=state,Values=available --query 'AvailabilityZones[].ZoneName' --output text
  aws eks list-clusters --region "$region" --output table
  aws rds describe-db-instances --region "$region" --query 'DBInstances[].{DB:DBInstanceIdentifier,Status:DBInstanceStatus}' --output table
  aws kms list-aliases --region "$region" --query 'Aliases[?AliasName==`alias/aws/rds`].TargetKeyId' --output text
done
