output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

output "rds_endpoint" {
  value     = var.enable_rds ? module.rds[0].rds_endpoint : "RDS not enabled"
  sensitive = false
}
