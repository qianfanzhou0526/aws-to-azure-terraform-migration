variable "name_prefix" {
  description = "Resource name prefix (<project>-<env>)"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "resource_group_name" {
  description = "Resource Group name"
  type        = string
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
}

variable "vm_ids" {
  description = "Backend VM IDs to monitor"
  type        = list(string)
}

variable "appgw_id" {
  description = "Application Gateway ID to monitor"
  type        = string
}

variable "alert_emails" {
  description = "Email addresses notified by Action Group"
  type        = list(string)
}

variable "log_retention_days" {
  description = "Retention days of the Syslog table"
  type        = number
}

variable "error_patterns" {
  description = "Error patterns detected in Syslog (case-insensitive)"
  type        = list(string)

  # Alert の for_each key（小文字化・英数字以外を '-' に置換）が空・衝突しないことを確認する
  validation {
    condition = (
      length(var.error_patterns) > 0
      && alltrue([for p in var.error_patterns : can(regex("[a-z0-9]", lower(p)))])
      && length(distinct([for p in var.error_patterns : replace(lower(p), "/[^a-z0-9]+/", "-")])) == length(var.error_patterns)
    )
    error_message = "error_patterns must be non-empty, each pattern must contain an alphanumeric character, and patterns must be unique after normalization (lowercase, non-alphanumeric -> '-')."
  }
}

variable "syslog_facilities" {
  description = "Syslog facilities collected by DCR (simple web server: daemon, logger: user)"
  type        = list(string)
  default     = ["daemon", "syslog", "user"]
}

variable "syslog_log_levels" {
  description = "Syslog levels collected by DCR"
  type        = list(string)
  default     = ["Info", "Notice", "Warning", "Error", "Critical", "Alert", "Emergency"]
}

variable "cpu_threshold" {
  description = "VM CPU alert threshold (%)"
  type        = number
}

variable "appgw_response_5xx_threshold" {
  description = "Threshold per minute of 5xx responses returned to clients via Application Gateway (ResponseStatus)"
  type        = number
}

variable "backend_response_5xx_threshold" {
  description = "Threshold per minute of 5xx responses returned by backends to Application Gateway (BackendResponseStatus)"
  type        = number
}

variable "unhealthy_host_threshold" {
  description = "Unhealthy backend host count threshold"
  type        = number
}
