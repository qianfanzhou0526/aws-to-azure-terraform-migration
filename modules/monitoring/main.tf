# =============================
# Log Analytics Workspace
# =============================
# PerGB2018 の Workspace 既定保持期間は最小 30 日のため、Workspace は 30 日とし、
# 収集対象の Syslog テーブルにテーブル単位で設計値（7日）の保持期間を設定する。
resource "azurerm_log_analytics_workspace" "this" {
  name                = "${var.name_prefix}-law"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

resource "azurerm_log_analytics_workspace_table" "syslog" {
  workspace_id      = azurerm_log_analytics_workspace.this.id
  name              = "Syslog"
  retention_in_days = var.log_retention_days
}

# =============================
# Action Group (Email)
# =============================
resource "azurerm_monitor_action_group" "this" {
  name                = "${var.name_prefix}-ag"
  resource_group_name = var.resource_group_name
  short_name          = substr(replace(var.name_prefix, "-", ""), 0, 12)
  tags                = var.tags

  dynamic "email_receiver" {
    for_each = var.alert_emails
    content {
      name                    = "email-${email_receiver.key}"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}
