locals {
  standalone = local.primary || var.dr_method == "backup"
  replica    = !local.primary && var.dr_method == "replica"
}

resource "random_password" "rds_admin" {
  count   = local.standalone ? 1 : 0
  length  = 32
  special = false
}

resource "random_password" "application" {
  for_each = local.primary ? toset(["ngo", "donation"]) : toset([])
  length   = 32
  special  = false
}

resource "aws_db_subnet_group" "postgres" {
  name       = local.prefix
  subnet_ids = module.network.private_subnet_ids
}

resource "aws_security_group" "postgres" {
  name        = "${local.prefix}-postgres"
  description = "PostgreSQL for private cluster workloads"
  vpc_id      = module.network.vpc_id
  ingress {
    description = "PostgreSQL inside the VPC"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [module.network.vpc_cidr]
  }
}

resource "aws_db_instance" "postgres" {
  identifier              = local.prefix
  instance_class          = var.db_class
  db_subnet_group_name    = aws_db_subnet_group.postgres.name
  vpc_security_group_ids  = [aws_security_group.postgres.id]
  publicly_accessible     = false
  multi_az                = false
  storage_encrypted       = true
  kms_key_id              = local.replica ? "arn:aws:kms:${var.region}:${var.account_id}:alias/aws/rds" : null
  backup_retention_period = 1
  apply_immediately       = true
  skip_final_snapshot     = true

  engine              = local.standalone ? "postgres" : null
  engine_version      = local.standalone ? "16" : null
  allocated_storage   = local.standalone ? 20 : null
  storage_type        = local.standalone ? "gp3" : null
  username            = local.standalone ? "solidary_admin" : null
  password            = local.standalone ? random_password.rds_admin[0].result : null
  replicate_source_db = local.replica && !var.promoted ? var.source_db_arn : null

  lifecycle {
    precondition {
      condition     = !local.replica || var.promoted || var.source_db_arn != null
      error_message = "O standby requer o ARN do PostgreSQL primário."
    }
  }
}
