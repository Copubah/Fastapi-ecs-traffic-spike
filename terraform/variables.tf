variable "aws_region" {
  default = "us-east-1"
}

variable "project" {
  default = "fastapi-ecs"
}

variable "ecr_image_uri" {
  description = "Full ECR image URI (e.g. 123456789.dkr.ecr.us-east-1.amazonaws.com/fastapi-ecs:latest)"
}

variable "alert_email" {
  description = "Email address for SNS alerts"
}

variable "enable_rds" {
  description = "Whether to provision RDS PostgreSQL"
  type        = bool
  default     = true
}

variable "db_password" {
  description = "RDS master password"
  sensitive   = true
  default     = "changeme123!"
}
