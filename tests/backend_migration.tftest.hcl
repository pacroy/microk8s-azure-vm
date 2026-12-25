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
  resource_group_name  = "test-rg"
  location             = "eastus"
  suffix               = "test"
  application_hostname = "bookstack.example.com"
}

override_resource {
  target          = azurerm_network_interface.main
  override_during = plan
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/networkInterfaces/test"
  }
}

override_resource {
  target          = azurerm_lb_backend_address_pool.private_ingress
  override_during = plan
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/loadBalancers/test/backendAddressPools/ingress"
  }
}

run "legacy_backend" {
  command   = apply
  state_key = "backend_migration"

  module {
    source = "./tests/fixtures/legacy-private-backend"
  }
}

run "migrate_to_nic" {
  command   = plan
  state_key = "backend_migration"

  assert {
    condition = (
      length(azurerm_lb_backend_address_pool_address.private_ingress) == 0 &&
      azurerm_network_interface_backend_address_pool_association.private_ingress.network_interface_id == azurerm_network_interface.main.id &&
      azurerm_network_interface_backend_address_pool_association.private_ingress.ip_configuration_name == "ipconfig1" &&
      azurerm_network_interface_backend_address_pool_association.private_ingress.backend_address_pool_id == azurerm_lb_backend_address_pool.private_ingress.id
    )
    error_message = "The old IP member must be removed and the private pool must use the VM NIC."
  }
}
