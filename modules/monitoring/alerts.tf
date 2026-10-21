# Azure Metric 名・評価条件は Azure の仕様に合わせて実装時に確定した値（実機検証で見直す）。

# =============================
# VM CPU (Percentage CPU)
# =============================
resource "azurerm_monitor_metric_alert" "vm_cpu_high" {
  count = length(var.vm_ids)

  name                = format("%s-vm-%02d-cpu-high", var.name_prefix, count.index + 1)
  resource_group_name = var.resource_group_name
  scopes              = [var.vm_ids[count.index]]
  description         = "VM CPU usage exceeds ${var.cpu_threshold}%"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Compute/virtualMachines"
    metric_name      = "Percentage CPU"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = var.cpu_threshold
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# =============================
# VM Availability
# =============================
resource "azurerm_monitor_metric_alert" "vm_unavailable" {
  count = length(var.vm_ids)

  name                = format("%s-vm-%02d-unavailable", var.name_prefix, count.index + 1)
  resource_group_name = var.resource_group_name
  scopes              = [var.vm_ids[count.index]]
  description         = "VM availability check failed"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT1M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Compute/virtualMachines"
    metric_name      = "VmAvailabilityMetric"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 1
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# =============================
# Azure Monitor Agent status (Heartbeat)
# =============================
# Heartbeat は AMA が Azure Monitor と正常に通信していることを示す。
# journald -> rsyslog -> AMA -> Syslog のログ収集経路全体を保証するものではない（README 参照）。
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "agent_heartbeat_missing" {
  name                 = "${var.name_prefix}-ama-heartbeat-missing"
  resource_group_name  = var.resource_group_name
  location             = var.location
  scopes               = [azurerm_log_analytics_workspace.this.id]
  description          = "Azure Monitor Agent heartbeat is missing on one or more backend VMs (AMA communication only; Syslog collection is not verified)"
  severity             = 2
  evaluation_frequency = "PT5M"
  window_duration      = "PT5M"
  tags                 = var.tags

  criteria {
    query                   = <<-KQL
      let targetVms = dynamic(${jsonencode([for id in var.vm_ids : lower(id)])});
      Heartbeat
      | where tolower(_ResourceId) in (targetVms)
      | summarize HeartbeatVMs = dcount(_ResourceId)
    KQL
    time_aggregation_method = "Minimum"
    metric_measure_column   = "HeartbeatVMs"
    operator                = "LessThan"
    threshold               = length(var.vm_ids)

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  auto_mitigation_enabled = true

  # 新規 Workspace ではデータ到着前に Heartbeat テーブルが解決できず、作成時の query validation が
  # 失敗する可能性があるため検証をスキップする（KQL / Alert の動作は実環境で確認する）。
  skip_query_validation = true

  action {
    action_groups = [azurerm_monitor_action_group.this.id]
  }

  # AMA / DCR 関連付けの構成後に作成する
  depends_on = [azurerm_monitor_data_collection_rule_association.syslog]
}

# =============================
# Application Gateway response 5xx (ResponseStatus)
# =============================
# Application Gateway を経由してクライアントへ返却された 5xx レスポンス。
# （Backend が返した 5xx は BackendResponseStatus で区別して監視する）
resource "azurerm_monitor_metric_alert" "appgw_response_5xx" {
  name                = "${var.name_prefix}-agw-response-5xx-high"
  resource_group_name = var.resource_group_name
  scopes              = [var.appgw_id]
  description         = "5xx responses returned to clients via Application Gateway (ResponseStatus) exceed ${var.appgw_response_5xx_threshold} per minute"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT1M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Network/applicationGateways"
    metric_name      = "ResponseStatus"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = var.appgw_response_5xx_threshold

    dimension {
      name     = "HttpStatusGroup"
      operator = "Include"
      values   = ["5xx"]
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# =============================
# Backend response 5xx (BackendResponseStatus)
# =============================
# Backend が Application Gateway へ返した 5xx レスポンス。
resource "azurerm_monitor_metric_alert" "backend_response_5xx" {
  name                = "${var.name_prefix}-agw-backend-response-5xx-high"
  resource_group_name = var.resource_group_name
  scopes              = [var.appgw_id]
  description         = "5xx responses returned by backends to Application Gateway (BackendResponseStatus) exceed ${var.backend_response_5xx_threshold} per minute"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT1M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Network/applicationGateways"
    metric_name      = "BackendResponseStatus"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = var.backend_response_5xx_threshold

    dimension {
      name     = "HttpStatusGroup"
      operator = "Include"
      values   = ["5xx"]
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# =============================
# Backend Health (Unhealthy Host Count)
# =============================
resource "azurerm_monitor_metric_alert" "unhealthy_hosts" {
  name                = "${var.name_prefix}-agw-unhealthy-hosts"
  resource_group_name = var.resource_group_name
  scopes              = [var.appgw_id]
  description         = "Application Gateway has unhealthy backend hosts"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Network/applicationGateways"
    metric_name      = "UnhealthyHostCount"
    aggregation      = "Maximum"
    operator         = "GreaterThanOrEqual"
    threshold        = var.unhealthy_host_threshold
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# =============================
# Log Error Patterns (Syslog / KQL)
# =============================
# 対象エラーパターンを1回以上検知した場合に通知する。KQL の has は大文字小文字を区別しない。
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "log_error" {
  for_each = { for p in var.error_patterns : replace(lower(p), "/[^a-z0-9]+/", "-") => p }

  name                 = "${var.name_prefix}-log-error-${each.key}"
  resource_group_name  = var.resource_group_name
  location             = var.location
  scopes               = [azurerm_log_analytics_workspace.this.id]
  description          = "Syslog contains error pattern: ${each.value}"
  severity             = 2
  evaluation_frequency = "PT5M"
  window_duration      = "PT5M"
  tags                 = var.tags

  criteria {
    query                   = <<-KQL
      Syslog
      | where SyslogMessage has ${jsonencode(each.value)}
    KQL
    time_aggregation_method = "Count"
    operator                = "GreaterThanOrEqual"
    threshold               = 1

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  auto_mitigation_enabled = true

  # 新規 Workspace では Syslog データ到着前の query validation が失敗する可能性があるため検証をスキップする
  #（KQL / Alert の動作は実環境で確認する）。
  skip_query_validation = true

  action {
    action_groups = [azurerm_monitor_action_group.this.id]
  }

  # Syslog テーブル保持期間設定および AMA / DCR 関連付けの構成後に作成する
  depends_on = [
    azurerm_log_analytics_workspace_table.syslog,
    azurerm_monitor_data_collection_rule_association.syslog,
  ]
}
