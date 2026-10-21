# =============================
# Azure Monitor Workbook (CloudWatch Dashboard 相当の監視ビュー)
# =============================
locals {
  subscription_id = split("/", var.appgw_id)[2]

  vm_type    = "microsoft.compute/virtualmachines"
  appgw_type = "microsoft.network/applicationgateways"

  # Workbook metric aggregation: 1 = Sum, 3 = Maximum, 4 = Average
  metric_charts = [
    {
      name         = "vm-cpu"
      title        = "VM CPU Utilization (%)"
      resource_ids = var.vm_ids
      type         = local.vm_type
      metrics      = [{ metric = "Percentage CPU", aggregation = 4, split_by = null }]
    },
    {
      name         = "vm-availability"
      title        = "VM Availability"
      resource_ids = var.vm_ids
      type         = local.vm_type
      metrics      = [{ metric = "VmAvailabilityMetric", aggregation = 4, split_by = null }]
    },
    {
      name         = "agw-response-status"
      title        = "Responses to Clients via Application Gateway (ResponseStatus)"
      resource_ids = [var.appgw_id]
      type         = local.appgw_type
      metrics      = [{ metric = "ResponseStatus", aggregation = 1, split_by = "HttpStatusGroup" }]
    },
    {
      name         = "agw-backend-response-status"
      title        = "Backend Responses to Application Gateway (BackendResponseStatus)"
      resource_ids = [var.appgw_id]
      type         = local.appgw_type
      metrics      = [{ metric = "BackendResponseStatus", aggregation = 1, split_by = "HttpStatusGroup" }]
    },
    {
      name         = "agw-response-time"
      title        = "Response Time (ms)"
      resource_ids = [var.appgw_id]
      type         = local.appgw_type
      metrics = [
        { metric = "ApplicationGatewayTotalTime", aggregation = 4, split_by = null },
        { metric = "BackendLastByteResponseTime", aggregation = 4, split_by = null },
      ]
    },
    {
      name         = "agw-backend-health"
      title        = "Backend Health (Healthy / Unhealthy Hosts)"
      resource_ids = [var.appgw_id]
      type         = local.appgw_type
      metrics = [
        { metric = "HealthyHostCount", aggregation = 4, split_by = null },
        { metric = "UnhealthyHostCount", aggregation = 4, split_by = null },
      ]
    },
    {
      name         = "agw-requests"
      title        = "Total Requests"
      resource_ids = [var.appgw_id]
      type         = local.appgw_type
      metrics      = [{ metric = "TotalRequests", aggregation = 1, split_by = null }]
    },
  ]

  metric_items = [
    for c in local.metric_charts : {
      type = 10
      name = c.name
      content = {
        chartId      = c.name
        version      = "MetricsItem/2.0"
        size         = 0
        chartType    = 2
        resourceType = c.type
        metricScope  = 0
        resourceIds  = c.resource_ids
        timeContext  = { durationMs = 3600000 }
        metrics = [
          for m in c.metrics : {
            namespace   = c.type
            metric      = "${c.type}--${m.metric}"
            aggregation = m.aggregation
            splitBy     = m.split_by
          }
        ]
        title        = c.title
        gridSettings = { rowLimit = 10000 }
      }
      customWidth = "50"
    }
  ]

  alert_status_item = {
    type = 3
    name = "alert-status"
    content = {
      version                 = "KqlItem/1.0"
      title                   = "Alert Status"
      queryType               = 1
      resourceType            = "microsoft.resources/tenants"
      crossComponentResources = ["/subscriptions/${local.subscription_id}"]
      size                    = 0
      query                   = <<-KQL
        alertsmanagementresources
        | where type =~ 'microsoft.alertsmanagement/alerts'
        | where tolower(tostring(properties.essentials.targetResourceGroup)) == '${lower(var.resource_group_name)}'
        | project StartTime = todatetime(properties.essentials.startDateTime),
                  AlertRule = tostring(properties.essentials.alertRule),
                  Severity = tostring(properties.essentials.severity),
                  MonitorCondition = tostring(properties.essentials.monitorCondition),
                  AlertState = tostring(properties.essentials.alertState),
                  Target = tostring(properties.essentials.targetResourceName)
        | order by StartTime desc
      KQL
    }
  }

  log_error_item = {
    type = 3
    name = "log-errors"
    content = {
      version                 = "KqlItem/1.0"
      title                   = "Syslog Error Patterns"
      queryType               = 0
      resourceType            = "microsoft.operationalinsights/workspaces"
      crossComponentResources = [azurerm_log_analytics_workspace.this.id]
      size                    = 0
      visualization           = "timechart"
      timeContext             = { durationMs = 3600000 }
      query                   = <<-KQL
        let patterns = dynamic(${jsonencode(var.error_patterns)});
        Syslog
        | where SyslogMessage has_any (patterns)
        | summarize Errors = count() by bin(TimeGenerated, 5m), Computer
      KQL
    }
  }
}

resource "azurerm_application_insights_workbook" "this" {
  name                = uuidv5("url", "${var.resource_group_name}/${var.name_prefix}-workbook")
  resource_group_name = var.resource_group_name
  location            = var.location
  display_name        = "${var.name_prefix}-monitoring-workbook"
  source_id           = lower(azurerm_log_analytics_workspace.this.id)
  tags                = var.tags

  data_json = jsonencode({
    version = "Notebook/1.0"
    items = concat(
      local.metric_items,
      [local.alert_status_item, local.log_error_item],
    )
    isLocked            = false
    fallbackResourceIds = ["Azure Monitor"]
  })
}
