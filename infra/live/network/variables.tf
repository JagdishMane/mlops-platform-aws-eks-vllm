variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "mlops"
}

variable "environment" {
  description = "Environment name (dev, stage...)."
  type        = string
  default     = "dev"
}
