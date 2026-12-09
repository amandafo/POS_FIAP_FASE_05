locals {
  primary = var.role == "primary"
  prefix  = "solidarytech-${var.role}"
  vpc     = local.primary ? "10.50" : "10.60"
  tags = {
    Project     = "SolidaryTech"
    Environment = "Production"
    CostCenter  = "NGO-Core"
    RegionRole  = var.role
    ManagedBy   = "Terraform"
  }
  services = toset(["solidarytech/ngo-service", "solidarytech/donation-service", "solidarytech/volunteer-service"])
}

module "network" {
  source               = "../modules/network"
  name_prefix          = local.prefix
  vpc_cidr             = "${local.vpc}.0.0/16"
  availability_zones   = slice(data.aws_availability_zones.available.names, 0, 2)
  public_subnet_cidrs  = ["${local.vpc}.1.0/24", "${local.vpc}.2.0/24"]
  private_subnet_cidrs = ["${local.vpc}.11.0/24", "${local.vpc}.12.0/24"]
  cluster_name         = local.prefix
  tags                 = local.tags
}

module "eks" {
  source              = "../modules/eks"
  cluster_name        = local.prefix
  lab_role_arn        = data.aws_iam_role.lab.arn
  private_subnet_ids  = module.network.private_subnet_ids
  kubernetes_version  = "1.35"
  node_instance_types = [var.node_type]
  node_desired_size   = local.primary ? var.primary_nodes : 1
  node_min_size       = 1
  node_max_size       = 3
  tags                = local.tags
}

module "ecr" {
  source           = "../modules/ecr"
  repository_names = local.services
  tags             = local.tags
}

resource "aws_sqs_queue" "dlq" {
  name                      = "${local.prefix}-donations-dlq"
  sqs_managed_sse_enabled   = true
  message_retention_seconds = 1209600
}

resource "aws_sqs_queue" "donations" {
  name                       = "${local.prefix}-donations"
  sqs_managed_sse_enabled    = true
  visibility_timeout_seconds = 60
  receive_wait_time_seconds  = 20
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 5
  })
}

resource "aws_dynamodb_table" "volunteers" {
  count            = local.primary ? 1 : 0
  name             = "SolidaryTechVolunteers"
  billing_mode     = "PAY_PER_REQUEST"
  hash_key         = "volunteer_id"
  stream_enabled   = var.replicate_volunteers
  stream_view_type = var.replicate_volunteers ? "NEW_AND_OLD_IMAGES" : null
  attribute {
    name = "volunteer_id"
    type = "S"
  }
  attribute {
    name = "ngo_id"
    type = "N"
  }
  global_secondary_index {
    name = "by-ngo"
    key_schema {
      attribute_name = "ngo_id"
      key_type       = "HASH"
    }
    projection_type = "ALL"
  }
  point_in_time_recovery {
    enabled = true
  }
  dynamic "replica" {
    for_each = var.replicate_volunteers ? [var.secondary_region] : []
    content {
      region_name            = replica.value
      point_in_time_recovery = true
      propagate_tags         = true
    }
  }
}
