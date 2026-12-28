resource "azurerm_network_security_group" "default" {
  name                = join("-", [module.naming.network_security_group.name, "default"])
  location            = local.location
  resource_group_name = local.resource_group_name

  security_rule {
    name                       = "AllowControlFromAzureCloud"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = length(var.control_access_ip_ranges) == 1 ? var.control_access_ip_ranges[0] : null
    source_address_prefixes    = length(var.control_access_ip_ranges) == 1 ? null : var.control_access_ip_ranges
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_ranges    = [local.ssh_vm_port, "16443"]
  }

  dynamic "security_rule" {
    for_each = length(var.control_access_ip_ranges) == 1 && try(var.control_access_ip_ranges[0] == "AzureCloud", false) ? [] : [1]

    content {
      name                       = "AllowControlHealthProbe"
      priority                   = 125
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_address_prefix      = "AzureLoadBalancer"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_ranges    = [local.ssh_vm_port]
    }
  }

  dynamic "security_rule" {
    for_each = length(var.control_access_ip_ranges) == 1 && try(var.control_access_ip_ranges[0] == "AzureCloud", false) ? [] : [1]

    content {
      name                       = "DenyOtherControl"
      priority                   = 130
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "Tcp"
      source_address_prefix      = "*"
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_ranges    = [local.ssh_vm_port, "16443"]
    }
  }

  security_rule {
    name                       = "AllowPrivateLinkIngress"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = cidrsubnet(local.address_space, 8, 1)
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_ranges    = [local.https_port]
  }

  security_rule {
    name                       = "AllowIngressHealthProbe"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = "AzureLoadBalancer"
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_ranges    = [local.https_port]
  }

  dynamic "security_rule" {
    for_each = !var.retain_public_web ? [] : length(var.http_access_rules) == 0 ? [{
      name = "AllowHTTPsFromInternet", source_ip_ranges = ["Internet"]
    }] : var.http_access_rules

    content {
      name                       = security_rule.value.name
      priority                   = 200 + security_rule.key * 10
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_address_prefix      = length(security_rule.value.source_ip_ranges) == 1 ? security_rule.value.source_ip_ranges[0] : null
      source_address_prefixes    = length(security_rule.value.source_ip_ranges) == 1 ? null : security_rule.value.source_ip_ranges
      source_port_range          = "*"
      destination_address_prefix = "*"
      destination_port_ranges    = [local.http_port, local.https_port]
    }
  }

  security_rule {
    name                       = "DenyOtherWebIngress"
    priority                   = 4095
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "Tcp"
    source_address_prefix      = "*"
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_ranges    = [local.http_port, local.https_port]
  }
}

removed {
  from = azurerm_network_security_rule.allow_https

  lifecycle {
    destroy = false
  }
}

removed {
  from = azurerm_network_security_rule.allow_azurecloud

  lifecycle {
    destroy = false
  }
}

resource "azurerm_virtual_network" "main" {
  name                = module.naming.virtual_network.name
  resource_group_name = local.resource_group_name
  location            = local.location

  address_space = [local.address_space]

  subnet {
    name             = "default"
    address_prefixes = [cidrsubnet(local.address_space, 8, 0)]
    security_group   = azurerm_network_security_group.default.id
  }

  subnet {
    name                                          = "private-link-nat"
    address_prefixes                              = [cidrsubnet(local.address_space, 8, 1)]
    private_link_service_network_policies_enabled = false
  }
}

resource "azurerm_network_interface" "main" {
  name                           = module.naming.network_interface.name
  resource_group_name            = local.resource_group_name
  location                       = local.location
  accelerated_networking_enabled = true

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = "${azurerm_virtual_network.main.id}/subnets/default"
    private_ip_address_allocation = "Static"
    private_ip_address            = cidrhost(cidrsubnet(local.address_space, 8, 0), 4)
  }
}

resource "azurerm_linux_virtual_machine" "main" {
  name                = module.naming.linux_virtual_machine.name
  resource_group_name = local.resource_group_name
  location            = local.location

  size                       = local.size
  admin_username             = local.admin_username
  network_interface_ids      = [azurerm_network_interface.main.id]
  encryption_at_host_enabled = true
  provision_vm_agent         = true

  patch_mode                                             = "AutomaticByPlatform"
  patch_assessment_mode                                  = "AutomaticByPlatform"
  bypass_platform_safety_checks_on_user_schedule_enabled = true

  admin_ssh_key {
    username   = local.admin_username
    public_key = local.public_key
  }

  boot_diagnostics {}

  os_disk {
    name                 = join("-", ["osdisk", module.naming.linux_virtual_machine.name])
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }

  source_image_reference {
    offer     = "ubuntu-24_04-lts"
    publisher = "Canonical"
    sku       = "server"
    version   = "latest"
  }

  identity {
    type = "SystemAssigned"
  }

  lifecycle {
    ignore_changes = [tags]
  }

  custom_data = data.cloudinit_config.init.rendered
}


resource "azurerm_maintenance_configuration" "main" {
  name                     = "mc-${local.suffix}"
  resource_group_name      = local.resource_group_name
  location                 = local.location
  scope                    = "InGuestPatch"
  in_guest_user_patch_mode = "User"

  window {
    start_date_time = "${local.vm_update_schedule_start_date} 00:00"
    duration        = "01:30"
    time_zone       = "UTC"
    recur_every     = "Day"
  }
  install_patches {
    reboot = "IfRequired"
    linux {
      classifications_to_include = ["Critical", "Security"]
    }
  }
}

resource "azurerm_maintenance_assignment_virtual_machine" "main" {
  location                     = local.location
  maintenance_configuration_id = azurerm_maintenance_configuration.main.id
  virtual_machine_id           = azurerm_linux_virtual_machine.main.id
}