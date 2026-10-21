locals {
  ip_configuration_name = "internal"

  custom_data = templatefile("${path.module}/templates/cloud-init.yaml.tftpl", {
    http_port    = var.http_port
    service_name = var.web_service_name
  })
}

# =============================
# Network Interface（Public IP なし）
# =============================
resource "azurerm_network_interface" "this" {
  count = var.vm_count

  name                = format("%s-vm-%02d-nic", var.name_prefix, count.index + 1)
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  ip_configuration {
    name                          = local.ip_configuration_name
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
  }
}

# =============================
# Backend VM
# =============================
resource "azurerm_linux_virtual_machine" "this" {
  count = var.vm_count

  name                = format("%s-vm-%02d", var.name_prefix, count.index + 1)
  location            = var.location
  resource_group_name = var.resource_group_name
  size                = var.vm_size

  # 2台を異なる Availability Zone へ分散配置する（zones が空の場合は Zone 指定なし）
  zone = length(var.zones) > 0 ? var.zones[count.index] : null

  network_interface_ids = [azurerm_network_interface.this[count.index].id]

  # SSH 公開鍵認証のみ（パスワード認証は無効）
  admin_username                  = var.admin_username
  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.admin_ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_storage_account_type
  }

  source_image_reference {
    publisher = var.image.publisher
    offer     = var.image.offer
    sku       = var.image.sku
    version   = var.image.version
  }

  # Azure Monitor Agent の認証に使用する
  identity {
    type = "SystemAssigned"
  }

  custom_data = base64encode(local.custom_data)

  tags = var.tags

  lifecycle {
    precondition {
      condition     = length(var.zones) == 0 || var.vm_count <= length(var.zones)
      error_message = "When zones is set, vm_count must not exceed length(zones) so that each VM is placed in a different zone."
    }
  }
}
