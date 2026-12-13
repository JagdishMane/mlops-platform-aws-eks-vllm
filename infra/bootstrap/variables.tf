variable "region" {
  description = "AWS region for the state bucket and the whole platform."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Short project name, used as a prefix for resource names."
  type        = string
  default     = "mlops-platform"
}

variable "budget_alert_email" {
  description = "Email address that receives AWS Budgets alerts. Leave empty to skip creating the budget."
  type        = string
  default     = ""
}

variable "monthly_budget_usd" {
  description = "Monthly cost budget in USD. Alerts fire at 33%, 66% and 100% of this (≈ $50 / $100 / $150 by default)."
  type        = number
  default     = 150
}
