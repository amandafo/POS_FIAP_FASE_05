output "region" { value = var.region }
output "cluster" { value = module.eks.cluster_name }
output "database_arn" { value = aws_db_instance.postgres.arn }
output "database_host" { value = aws_db_instance.postgres.address }
output "queue_url" { value = aws_sqs_queue.donations.url }
output "registry" { value = module.ecr.repository_urls }
output "vpc_id" { value = module.network.vpc_id }
output "db_credentials" {
  sensitive = true
  value = local.primary ? {
    admin    = random_password.rds_admin[0].result
    ngo      = random_password.application["ngo"].result
    donation = random_password.application["donation"].result
  } : null
}

output "admin_password" {
  sensitive = true
  value     = local.standalone ? random_password.rds_admin[0].result : null
}
output "dr_method" { value = var.dr_method }
