resource "azurerm_lb" "private_ingress" {
  name                = "lb-private-${local.suffix}"
  resource_group_name = local.resource_group_name
  location            = local.location
  sku                 = "Standard"

  frontend_ip_configuration {
    name                          = "private-ingress"
    subnet_id                     = "${azurerm_virtual_network.main.id}/subnets/default"
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_lb_backend_address_pool" "private_ingress" {
  loadbalancer_id = azurerm_lb.private_ingress.id
  name            = "ingress"
}

resource "azurerm_lb_backend_address_pool_address" "private_ingress" {
  name                    = "vm"
  backend_address_pool_id = azurerm_lb_backend_address_pool.private_ingress.id
  virtual_network_id      = azurerm_virtual_network.main.id
  ip_address              = azurerm_linux_virtual_machine.main.private_ip_address
}

resource "azurerm_lb_probe" "private_ingress" {
  loadbalancer_id = azurerm_lb.private_ingress.id
  name            = "https-nodeport"
  protocol        = "Tcp"
  port            = local.https_port
}

resource "azurerm_lb_rule" "private_https" {
  loadbalancer_id                = azurerm_lb.private_ingress.id
  name                           = "https"
  protocol                       = "Tcp"
  frontend_port                  = 443
  backend_port                   = local.https_port
  frontend_ip_configuration_name = "private-ingress"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.private_ingress.id]
  probe_id                       = azurerm_lb_probe.private_ingress.id
  disable_outbound_snat          = true
}

resource "azurerm_private_link_service" "ingress" {
  name                = "pls-ingress-${local.suffix}"
  resource_group_name = local.resource_group_name
  location            = local.location

  load_balancer_frontend_ip_configuration_ids = [azurerm_lb.private_ingress.frontend_ip_configuration[0].id]

  nat_ip_configuration {
    name      = "primary"
    subnet_id = "${azurerm_virtual_network.main.id}/subnets/private-link-nat"
    primary   = true
  }
}
