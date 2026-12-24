terraform {
  required_version = "~> 1.15"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.80.0"
    }
  }
}

resource "azurerm_lb_backend_address_pool_address" "private_ingress" {
  name                    = "vm"
  backend_address_pool_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/loadBalancers/test/backendAddressPools/ingress"
  virtual_network_id      = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test"
  ip_address              = "172.16.0.4"
}
