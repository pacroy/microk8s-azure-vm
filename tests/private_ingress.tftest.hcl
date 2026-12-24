mock_provider "azurerm" {
  mock_resource "azurerm_virtual_network" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/virtualNetworks/test"
    }
  }
}
mock_provider "random" {}
mock_provider "tls" {}
mock_provider "cloudinit" {}

variables {
  resource_group_name  = "test-rg"
  location             = "eastus"
  suffix               = "test"
  application_hostname = "bookstack.example.com"
}

run "private_by_default" {
  command = plan

  assert {
    condition = (
      length(azurerm_lb_rule.http) == 0 &&
      length(azurerm_lb_rule.https) == 0 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "DenyOtherWebIngress"]).access == "Deny" &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowPrivateLinkIngress"]).source_address_prefix == cidrsubnet(var.address_space, 8, 1) &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowIngressHealthProbe"]).source_address_prefix == "AzureLoadBalancer" &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowControlFromAzureCloud"]).source_address_prefix == "AzureCloud" &&
      azurerm_lb_rule.kubectl.backend_port == 16443 &&
      azurerm_lb_outbound_rule.main.protocol == "All" &&
      length(azurerm_lb_backend_address_pool_address.private_ingress) == 0 &&
      azurerm_network_interface_backend_address_pool_association.private_ingress.ip_configuration_name == azurerm_network_interface.main.ip_configuration[0].name &&
      one([for subnet in azurerm_virtual_network.main.subnet : subnet if subnet.name == "private-link-nat"]).private_link_service_network_policies_enabled == false
    )
    error_message = "The default configuration must deny direct ingress and allow the Private Link NAT subnet."
  }

  assert {
    condition = (
      azurerm_cdn_frontdoor_profile.main.sku_name == "Premium_AzureFrontDoor" &&
      azurerm_cdn_frontdoor_firewall_policy.main.mode == "Detection" &&
      azurerm_cdn_frontdoor_origin.main.certificate_name_check_enabled &&
      azurerm_cdn_frontdoor_origin.main.host_name == var.application_hostname &&
      azurerm_cdn_frontdoor_origin.main.origin_host_header == var.application_hostname &&
      azurerm_cdn_frontdoor_origin.main.private_link[0].location == "southeastasia" &&
      azurerm_cdn_frontdoor_origin_group.main.health_probe[0].protocol == "Https" &&
      length(azurerm_cdn_frontdoor_route.main) == 0
    )
    error_message = "Front Door must start in Detection mode, validate the application origin and defer the route."
  }
}

run "private_link_region_override" {
  command = plan

  variables {
    frontdoor_private_link_location = "eastus"
  }

  assert {
    condition     = azurerm_cdn_frontdoor_origin.main.private_link[0].location == "eastus"
    error_message = "The Private Link region must respect an explicit override."
  }
}

run "detection_route" {
  command = plan

  variables {
    frontdoor_route_enabled = true
  }

  assert {
    condition = (
      azurerm_cdn_frontdoor_firewall_policy.main.mode == "Detection" &&
      length(azurerm_cdn_frontdoor_security_policy.main) == 1 &&
      azurerm_cdn_frontdoor_route.main[0].forwarding_protocol == "HttpsOnly"
    )
    error_message = "The initial active route must use the Detection-mode WAF and HTTPS origin."
  }
}

run "cutover" {
  command = plan

  variables {
    frontdoor_route_enabled = true
    waf_mode                = "Prevention"
  }

  assert {
    condition = (
      azurerm_cdn_frontdoor_route.main[0].forwarding_protocol == "HttpsOnly" &&
      azurerm_cdn_frontdoor_route.main[0].https_redirect_enabled &&
      !azurerm_cdn_frontdoor_route.main[0].link_to_default_domain &&
      azurerm_cdn_frontdoor_firewall_policy.main.mode == "Prevention" &&
      length(azurerm_cdn_frontdoor_security_policy.main) == 1 &&
      length(azurerm_cdn_frontdoor_custom_domain_association.main) == 1
    )
    error_message = "The enabled route must use HTTPS and an associated Prevention-mode WAF."
  }
}

run "legacy_migration" {
  command = plan

  variables {
    retain_public_web = true
  }

  assert {
    condition = (
      length(azurerm_lb_rule.http) == 1 &&
      length(azurerm_lb_rule.https) == 1 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "AllowHTTPsFromInternet"]).source_address_prefix == "Internet"
    )
    error_message = "The explicit migration flag must retain the legacy public web path."
  }
}
