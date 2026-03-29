variable "project" {}
variable "vpc_id" {}
variable "private_subnet_ids" { type = list(string) }
variable "ecs_sg_id" {}
variable "db_password" { sensitive = true }
