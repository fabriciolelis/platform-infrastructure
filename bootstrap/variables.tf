variable "budget_alert_email" {
  description = "E-mail address of the budget owner, who receives the budget alerts. Kept out of Git: set it in terraform.tfvars, which is ignored."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.budget_alert_email))
    error_message = "budget_alert_email must be an e-mail address."
  }

  # The example in terraform.tfvars.example passes the check above, and AWS
  # accepts it without a word, so the alerts would reach no one.
  validation {
    condition     = !can(regex("@example\\.(com|org|net)$", lower(var.budget_alert_email)))
    error_message = "budget_alert_email is still the example address: set the budget owner's e-mail in terraform.tfvars."
  }

  sensitive = true
}
