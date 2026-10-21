output "log_analytics_workspace_id" {
  description = "Log Analytics Workspace ID"
  value       = azurerm_log_analytics_workspace.this.id
}

output "action_group_id" {
  description = "Action Group ID"
  value       = azurerm_monitor_action_group.this.id
}

output "data_collection_rule_id" {
  description = "Data Collection Rule ID"
  value       = azurerm_monitor_data_collection_rule.syslog.id
}

output "workbook_id" {
  description = "Azure Monitor Workbook ID"
  value       = azurerm_application_insights_workbook.this.id
}

output "alert_ids" {
  description = "Alert rule IDs"
  value = {
    vm_cpu_high             = azurerm_monitor_metric_alert.vm_cpu_high[*].id
    vm_unavailable          = azurerm_monitor_metric_alert.vm_unavailable[*].id
    agent_heartbeat_missing = azurerm_monitor_scheduled_query_rules_alert_v2.agent_heartbeat_missing.id
    appgw_response_5xx      = azurerm_monitor_metric_alert.appgw_response_5xx.id
    backend_response_5xx    = azurerm_monitor_metric_alert.backend_response_5xx.id
    unhealthy_hosts         = azurerm_monitor_metric_alert.unhealthy_hosts.id
    log_error               = { for k, v in azurerm_monitor_scheduled_query_rules_alert_v2.log_error : k => v.id }
  }
}
