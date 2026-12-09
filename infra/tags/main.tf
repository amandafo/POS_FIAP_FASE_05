terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
variable "account_id" { type = string }
variable "region" { type = string }
variable "role" {
  type = string
  validation {
    condition     = contains(["primary", "standby"], var.role)
    error_message = "Use primary ou standby."
  }
}
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]
}

data "aws_eks_node_group" "current" {
  cluster_name    = "solidarytech-${var.role}"
  node_group_name = "solidarytech-${var.role}-nodes"
}
data "aws_instances" "workers" {
  instance_tags = {
    "aws:autoscaling:groupName" = local.asg_name
  }
  instance_state_names = ["running", "pending", "stopped"]
}

data "aws_ebs_volumes" "workers" {
  filter {
    name   = "attachment.instance-id"
    values = data.aws_instances.workers.ids
  }
}

locals {
  asg_name = one(flatten(data.aws_eks_node_group.current.resources[*].autoscaling_groups[*].name))
  tags = {
    Project     = "SolidaryTech"
    Environment = "Production"
    CostCenter  = "NGO-Core"
  }
  worker_objects = toset(concat(data.aws_instances.workers.ids, data.aws_ebs_volumes.workers.ids))
  worker_tags = {
    for pair in setproduct(local.worker_objects, keys(local.tags)) :
    "${pair[0]}:${pair[1]}" => { id = pair[0], key = pair[1] }
  }
}

resource "aws_autoscaling_group_tag" "workers" {
  for_each               = local.tags
  autoscaling_group_name = local.asg_name
  tag {
    key                 = each.key
    value               = each.value
    propagate_at_launch = true
  }
}

resource "aws_ec2_tag" "workers" {
  for_each    = local.worker_tags
  resource_id = each.value.id
  key         = each.value.key
  value       = local.tags[each.value.key]
}

output "workers" {
  value = { ec2 = length(data.aws_instances.workers.ids), ebs = length(data.aws_ebs_volumes.workers.ids) }
}
