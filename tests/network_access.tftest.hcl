mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg"
    }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test"
    }
  }
}
mock_provider "random" {}
mock_provider "azapi" {}
mock_provider "tls" {}
mock_provider "cloudinit" {}

variables {
  resource_group_name             = "test-rg"
  location                        = "eastus"
  suffix                          = "test"
  application_hostname            = "bookstack.example.com"
  frontdoor_private_link_location = "eastus"
  retain_public_web               = true
}

run "default_access" {
  command = plan

  assert {
    condition = (
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowControlFromAzureCloud"]).priority == 100 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowControlFromAzureCloud"]).source_address_prefix == "AzureCloud" &&
      contains(one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowControlFromAzureCloud"]).destination_port_ranges, "16443") &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowHTTPsFromInternet"]).priority == 200 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowHTTPsFromInternet"]).source_address_prefix == "Internet"
    )
    error_message = "Default access must allow AzureCloud control and Internet HTTP/HTTPS."
  }
}

run "custom_http_access" {
  command = plan

  variables {
    http_access_rules = [
      { name = "FrontDoor", source_ip_ranges = ["AzureFrontDoor.Backend"] },
      { name = "Office", source_ip_ranges = ["192.0.2.0/24", "198.51.100.0/24"] }
    ]
  }

  assert {
    condition = (
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowControlFromAzureCloud"]).priority == 100 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "FrontDoor"]).source_address_prefix == "AzureFrontDoor.Backend" &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "Office"]).priority == 210 &&
      length(one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "Office"]).source_address_prefixes) == 2
    )
    error_message = "Custom HTTP rules must retain AzureCloud control access and support service tags."
  }
}

run "reordered_http_access" {
  command = plan

  variables {
    http_access_rules = [
      { name = "Office", source_ip_ranges = ["192.0.2.0/24", "198.51.100.0/24"] },
      { name = "FrontDoor", source_ip_ranges = ["AzureFrontDoor.Backend"] }
    ]
  }

  assert {
    condition = (
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "Office"]).priority == 200 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "FrontDoor"]).priority == 210
    )
    error_message = "Reordering must update both priorities together."
  }
}

run "insert_http_access" {
  command = plan

  variables {
    http_access_rules = [
      { name = "Partner", source_ip_ranges = ["203.0.113.0/24"] },
      { name = "Office", source_ip_ranges = ["192.0.2.0/24", "198.51.100.0/24"] },
      { name = "FrontDoor", source_ip_ranges = ["AzureFrontDoor.Backend"] }
    ]
  }

  assert {
    condition = (
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "Partner"]).priority == 200 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "Office"]).priority == 210 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "FrontDoor"]).priority == 220
    )
    error_message = "Inserting a rule must shift subsequent priorities."
  }
}

run "remove_http_access" {
  command = plan

  variables {
    http_access_rules = [
      { name = "FrontDoor", source_ip_ranges = ["AzureFrontDoor.Backend"] }
    ]
  }

  assert {
    condition = (
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "FrontDoor"]).priority == 200
    )
    error_message = "Removing preceding rules must shift remaining priorities."
  }
}
