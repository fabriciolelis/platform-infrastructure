variable "budget_alert_email" {
  description = "E-mail address of the budget owner, who receives the budget alerts. Kept out of Git: set it in terraform.tfvars, which is ignored."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.budget_alert_email))
    error_message = "budget_alert_email must be an e-mail address."
  }
}
