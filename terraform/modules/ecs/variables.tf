variable "project" {}
variable "vpc_id" {}
variable "private_subnet_ids" { type = list(string) }
variable "ecr_image_uri" {}
variable "alb_target_group_arn" {}
variable "alb_sg_id" {}
