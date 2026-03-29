terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

module "vpc" {
  source  = "./modules/vpc"
  project = var.project
}

module "alb" {
  source            = "./modules/alb"
  project           = var.project
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
}

module "ecs" {
  source             = "./modules/ecs"
  project            = var.project
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  ecr_image_uri      = var.ecr_image_uri
  alb_target_group_arn = module.alb.target_group_arn
  alb_sg_id          = module.alb.alb_sg_id
}

module "rds" {
  count              = var.enable_rds ? 1 : 0
  source             = "./modules/rds"
  project            = var.project
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  ecs_sg_id          = module.ecs.ecs_sg_id
  db_password        = var.db_password
}

module "monitoring" {
  source           = "./modules/monitoring"
  project          = var.project
  ecs_cluster_name = module.ecs.cluster_name
  ecs_service_name = module.ecs.service_name
  alb_arn_suffix   = module.alb.alb_arn_suffix
  tg_arn_suffix    = module.alb.tg_arn_suffix
  alert_email      = var.alert_email
}
