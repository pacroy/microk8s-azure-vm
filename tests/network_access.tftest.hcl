mock_provider "azurerm" {}
mock_provider "random" {}
mock_provider "tls" {}
mock_provider "cloudinit" {}

variables {
  resource_group_name = "test-rg"
  location            = "eastus"
  suffix              = "test"
}

run "default_access" {
  command = plan

  assert {
    condition = (
      azurerm_network_security_rule.allow_azurecloud.priority == 100 &&
      azurerm_network_security_rule.allow_azurecloud.source_address_prefix == "AzureCloud" &&
      contains(azurerm_network_security_rule.allow_azurecloud.destination_port_ranges, "16443")
    )
    error_message = "AzureCloud control access must always be allowed at priority 100."
  }
}

run "custom_http_access" {
  command = plan

  variables {
    http_access_rules = [
      { name = "FrontDoor", source_ip_ranges = ["AzureFrontDoor.Backend"] }
    ]
  }

  assert {
    condition = (
      azurerm_network_security_rule.allow_azurecloud.priority == 100 &&
      azurerm_network_security_rule.allow_azurecloud.source_address_prefix == "AzureCloud" &&
      azurerm_network_security_rule.allow_https["FrontDoor"].source_address_prefix == "AzureFrontDoor.Backend"
    )
    error_message = "Custom HTTP rules must retain AzureCloud control access and support service tags."
  }
}
