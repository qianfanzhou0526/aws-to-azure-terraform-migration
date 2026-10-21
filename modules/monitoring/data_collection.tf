# =============================
# Data Collection Rule (Syslog -> Log Analytics)
# =============================
# Custom Text Log / Custom Table は使用せず、Syslog を収集する。
resource "azurerm_monitor_data_collection_rule" "syslog" {
  name                = "${var.name_prefix}-dcr"
  location            = var.location
  resource_group_name = var.resource_group_name
  kind                = "Linux"
  tags                = var.tags

  destinations {
    log_analytics {
      name                  = "law"
      workspace_resource_id = azurerm_log_analytics_workspace.this.id
    }
  }

  data_flow {
    streams      = ["Microsoft-Syslog"]
    destinations = ["law"]
  }

  data_sources {
    syslog {
      name           = "syslog"
      facility_names = var.syslog_facilities
      log_levels     = var.syslog_log_levels
      streams        = ["Microsoft-Syslog"]
    }
  }
}

# =============================
# Azure Monitor Agent
# =============================
resource "azurerm_virtual_machine_extension" "ama" {
  count = length(var.vm_ids)

  name                       = "AzureMonitorLinuxAgent"
  virtual_machine_id         = var.vm_ids[count.index]
  publisher                  = "Microsoft.Azure.Monitor"
  type                       = "AzureMonitorLinuxAgent"
  type_handler_version       = "1.0"
  auto_upgrade_minor_version = true
  automatic_upgrade_enabled  = true
  tags                       = var.tags
}

resource "azurerm_monitor_data_collection_rule_association" "syslog" {
  count = length(var.vm_ids)

  name                    = "${var.name_prefix}-dcra-${format("%02d", count.index + 1)}"
  target_resource_id      = var.vm_ids[count.index]
  data_collection_rule_id = azurerm_monitor_data_collection_rule.syslog.id

  depends_on = [azurerm_virtual_machine_extension.ama]
}
