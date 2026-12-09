resource "random_password" "rds_admin" {
  count   = local.primary ? 1 : 0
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
  kms_key_id              = local.primary ? null : "arn:aws:kms:${var.region}:${var.account_id}:alias/aws/rds"
  backup_retention_period = 1
  apply_immediately       = true
  skip_final_snapshot     = true

  engine              = local.primary ? "postgres" : null
  engine_version      = local.primary ? "16" : null
  allocated_storage   = local.primary ? 20 : null
  storage_type        = local.primary ? "gp3" : null
  username            = local.primary ? "solidary_admin" : null
  password            = local.primary ? random_password.rds_admin[0].result : null
  replicate_source_db = local.primary || var.promoted ? null : var.source_db_arn

  lifecycle {
    precondition {
      condition     = local.primary || var.promoted || var.source_db_arn != null
      error_message = "O standby requer o ARN do PostgreSQL primário."
    }
  }
}
