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
  mock_resource "azurerm_cdn_frontdoor_profile" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Cdn/profiles/afd-test"
    }
  }
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.OperationalInsights/workspaces/law-test"
    }
  }
  mock_resource "azurerm_cdn_frontdoor_endpoint" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Cdn/profiles/afd-test/afdEndpoints/afd-abcdefg"
    }
  }
  mock_resource "azurerm_cdn_frontdoor_origin_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Cdn/profiles/afd-test/originGroups/private-ingress"
    }
  }
  mock_resource "azurerm_cdn_frontdoor_origin" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Cdn/profiles/afd-test/originGroups/private-ingress/origins/private-ingress"
    }
  }
  mock_resource "azurerm_cdn_frontdoor_custom_domain" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Cdn/profiles/afd-test/customDomains/application"
    }
  }
  mock_resource "azurerm_cdn_frontdoor_firewall_policy" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/frontDoorWebApplicationFirewallPolicies/wafabcdefg"
    }
  }
  mock_resource "azurerm_cdn_frontdoor_route" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Cdn/profiles/afd-test/afdEndpoints/afd-abcdefg/routes/application"
    }
  }
}
mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/frontDoorWebApplicationFirewallPolicies/wafabcdefg"
    }
  }
}
mock_provider "cloudinit" {
  mock_data "cloudinit_config" {
    defaults = {
      rendered = "ZmFrZQ=="
    }
  }
}

override_resource {
  target          = random_string.first_character
  override_during = plan
  values = {
    id     = "a"
    result = "a"
  }
}

override_resource {
  target          = random_string.six_character
  override_during = plan
  values = {
    id     = "bcdefg"
    result = "bcdefg"
  }
}

override_resource {
  target = azurerm_private_link_service.ingress
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/privateLinkServices/test"
  }
}

override_resource {
  target = azurerm_network_interface.main
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/networkInterfaces/test"
  }
}

override_resource {
  target = azurerm_public_ip.main
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/publicIPAddresses/test"
  }
}

override_resource {
  target = azurerm_lb.main
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/loadBalancers/public"
  }
}

override_resource {
  target = azurerm_lb.private_ingress
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/loadBalancers/private"
    frontend_ip_configuration = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/loadBalancers/private/frontendIPConfigurations/private-ingress"
    }
  }
}

override_resource {
  target = azurerm_lb_backend_address_pool.main
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/loadBalancers/public/backendAddressPools/main"
  }
}

override_resource {
  target = azurerm_lb_backend_address_pool.private_ingress
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/loadBalancers/private/backendAddressPools/ingress"
  }
}

override_resource {
  target = azurerm_lb_probe.vm_main
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/loadBalancers/public/probes/ssh"
  }
}

override_resource {
  target = azurerm_lb_probe.private_ingress
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/loadBalancers/private/probes/https"
  }
}

override_resource {
  target = azurerm_linux_virtual_machine.main
  values = {
    id                 = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Compute/virtualMachines/test"
    private_ip_address = "10.0.0.4"
  }
}

override_resource {
  target = azurerm_maintenance_configuration.main
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Maintenance/maintenanceConfigurations/test"
  }
}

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
      azurerm_cdn_frontdoor_profile.main[0].sku_name == "Premium_AzureFrontDoor" &&
      azapi_resource.frontdoor_firewall_policy[0].body.properties.policySettings.mode == "Detection" &&
      azurerm_cdn_frontdoor_origin.main[0].certificate_name_check_enabled &&
      azurerm_cdn_frontdoor_origin.main[0].host_name == var.application_hostname &&
      azurerm_cdn_frontdoor_origin.main[0].origin_host_header == var.application_hostname &&
      azurerm_cdn_frontdoor_origin.main[0].private_link[0].location == "southeastasia" &&
      azurerm_cdn_frontdoor_origin_group.main[0].health_probe[0].protocol == "Https" &&
      length(azurerm_cdn_frontdoor_route.main) == 0
    )
    error_message = "Front Door must start in Detection mode, validate the application origin and defer the route."
  }

}

run "logging_defaults" {
  command   = apply
  state_key = "logging_defaults"

  assert {
    condition = (
      azurerm_log_analytics_workspace.frontdoor[0].sku == "PerGB2018" &&
      azurerm_log_analytics_workspace.frontdoor[0].retention_in_days == 30 &&
      azurerm_log_analytics_workspace.frontdoor[0].daily_quota_gb == null &&
      output.frontdoor_log_workspace_id == azurerm_log_analytics_workspace.frontdoor[0].id &&
      output.frontdoor_log_workspace_name == azurerm_log_analytics_workspace.frontdoor[0].name &&
      azurerm_monitor_diagnostic_setting.frontdoor[0].target_resource_id == azurerm_cdn_frontdoor_profile.main[0].id &&
      azurerm_monitor_diagnostic_setting.frontdoor[0].log_analytics_workspace_id == output.frontdoor_log_workspace_id &&
      azurerm_monitor_diagnostic_setting.frontdoor[0].log_analytics_destination_type == "AzureDiagnostics" &&
      azurerm_monitor_diagnostic_setting.frontdoor[0].storage_account_id == null &&
      azurerm_monitor_diagnostic_setting.frontdoor[0].eventhub_authorization_rule_id == null &&
      toset([for log in azurerm_monitor_diagnostic_setting.frontdoor[0].enabled_log : log.category]) == toset(["FrontDoorAccessLog", "FrontDoorWebApplicationFirewallLog"]) &&
      length(azurerm_monitor_diagnostic_setting.frontdoor[0].enabled_metric) == 0
    )
    error_message = "Default diagnostics must send only access and WAF logs to the retained pay-as-you-go workspace."
  }
}

run "logging_disabled" {
  command = plan

  variables {
    enable_frontdoor_logging     = false
    frontdoor_log_retention_days = 60
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.frontdoor) == 0 && azurerm_log_analytics_workspace.frontdoor[0].retention_in_days == 60
    error_message = "Disabling logging must retain the workspace and honor retention."
  }
}

run "workspace_required_for_logging" {
  command = plan

  variables {
    retain_frontdoor_log_workspace = false
  }

  expect_failures = [var.retain_frontdoor_log_workspace]
}

run "invalid_retention" {
  command = plan

  variables {
    frontdoor_log_retention_days = 29
  }

  expect_failures = [var.frontdoor_log_retention_days]
}

run "workspace_explicitly_disabled" {
  command = plan

  variables {
    enable_frontdoor_logging       = false
    retain_frontdoor_log_workspace = false
  }

  assert {
    condition     = length(azurerm_log_analytics_workspace.frontdoor) == 0 && length(azurerm_monitor_diagnostic_setting.frontdoor) == 0 && output.frontdoor_log_workspace_id == null
    error_message = "Explicitly retiring the workspace must remove its output and diagnostics."
  }
}

run "private_link_region_override" {
  command = plan

  variables {
    frontdoor_private_link_location = "eastus"
  }

  assert {
    condition     = azurerm_cdn_frontdoor_origin.main[0].private_link[0].location == "eastus"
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
      azapi_resource.frontdoor_firewall_policy[0].body.properties.policySettings.mode == "Detection" &&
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
      azapi_resource.frontdoor_firewall_policy[0].body.properties.policySettings.mode == "Prevention" &&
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

run "frontdoor_requires_public_path_when_disabled" {
  command = plan

  variables {
    enable_frontdoor = false
  }

  expect_failures = [var.enable_frontdoor]
}

run "legacy_frontdoor" {
  command   = apply
  state_key = "legacy_frontdoor"

  module {
    source = "./tests/fixtures/legacy-frontdoor"
  }
}

run "migrate_frontdoor_addresses" {
  command   = plan
  state_key = "legacy_frontdoor"

  variables {
    frontdoor_route_enabled = true
  }

  assert {
    condition = (
      azurerm_cdn_frontdoor_profile.main[0].id == run.legacy_frontdoor.profile_id &&
      azurerm_cdn_frontdoor_endpoint.main[0].id == run.legacy_frontdoor.endpoint_id &&
      azurerm_cdn_frontdoor_origin_group.main[0].id == run.legacy_frontdoor.origin_group_id &&
      azurerm_cdn_frontdoor_origin.main[0].id == run.legacy_frontdoor.origin_id &&
      azurerm_cdn_frontdoor_custom_domain.main[0].id == run.legacy_frontdoor.custom_domain_id &&
      azapi_resource.frontdoor_firewall_policy[0].id == run.legacy_frontdoor.firewall_policy_id &&
      azurerm_cdn_frontdoor_security_policy.main[0].id == run.legacy_frontdoor.security_policy_id &&
      azurerm_cdn_frontdoor_route.main[0].id == run.legacy_frontdoor.route_id &&
      azurerm_cdn_frontdoor_custom_domain_association.main[0].id == run.legacy_frontdoor.association_id
    )
    error_message = "The default configuration must retain all existing unindexed Front Door resources."
  }
}

run "indexed_waf" {
  command   = apply
  state_key = "indexed_waf"

  module {
    source = "./tests/fixtures/indexed-waf"
  }
}

run "migrate_indexed_waf" {
  command   = plan
  state_key = "indexed_waf"

  assert {
    condition     = azapi_resource.frontdoor_firewall_policy[0].id == run.indexed_waf.firewall_policy_id
    error_message = "The indexed WAF must retain its resource ID during the provider move."
  }
}

run "remove_existing_frontdoor_profile" {
  command   = plan
  state_key = "legacy_frontdoor"

  variables {
    enable_frontdoor        = false
    retain_public_web       = true
    frontdoor_route_enabled = true
  }

  assert {
    condition     = length(azurerm_cdn_frontdoor_profile.main) == 0 && length(azurerm_lb_rule.https) == 1
    error_message = "Disabling an existing profile must retain the public HTTPS path."
  }
}

run "direct_public_mode" {
  command = plan

  variables {
    enable_frontdoor        = false
    retain_public_web       = true
    frontdoor_route_enabled = true
    http_access_rules = [
      { name = "Office", source_ip_ranges = ["192.0.2.0/24"] }
    ]
  }

  assert {
    condition = (
      length(azurerm_cdn_frontdoor_profile.main) == 0 &&
      length(azurerm_cdn_frontdoor_endpoint.main) == 0 &&
      length(azurerm_cdn_frontdoor_origin_group.main) == 0 &&
      length(azurerm_cdn_frontdoor_origin.main) == 0 &&
      length(azurerm_cdn_frontdoor_custom_domain.main) == 0 &&
      length(azapi_resource.frontdoor_firewall_policy) == 0 &&
      length(azurerm_cdn_frontdoor_security_policy.main) == 0 &&
      length(azurerm_cdn_frontdoor_route.main) == 0 &&
      length(azurerm_cdn_frontdoor_custom_domain_association.main) == 0 &&
      length(azurerm_monitor_diagnostic_setting.frontdoor) == 0 &&
      length(azurerm_log_analytics_workspace.frontdoor) == 1 &&
      output.frontdoor_hostname == null &&
      output.frontdoor_domain_validation_token == null &&
      length(azurerm_lb_rule.http) == 1 &&
      length(azurerm_lb_rule.https) == 1 &&
      one([for rule in azurerm_network_security_group.default.security_rule : rule if rule.name == "Office"]).source_address_prefix == "192.0.2.0/24"
    )
    error_message = "Direct mode must remove Front Door and retain the restricted public path."
  }
}

run "recreate_frontdoor" {
  command = plan

  variables {
    enable_frontdoor        = true
    retain_public_web       = true
    frontdoor_route_enabled = false
  }

  assert {
    condition = (
      length(azurerm_cdn_frontdoor_profile.main) == 1 &&
      length(azurerm_cdn_frontdoor_endpoint.main) == 1 &&
      length(azurerm_cdn_frontdoor_route.main) == 0 &&
      length(azurerm_lb_rule.http) == 1 &&
      length(azurerm_lb_rule.https) == 1
    )
    error_message = "Recreation must retain the direct path while deferring the Front Door route."
  }
}

run "transition_enabled" {
  command   = apply
  state_key = "frontdoor_transition"

  variables {
    retain_public_web       = true
    frontdoor_route_enabled = true
  }
}

run "enable_restrictions_plan" {
  command   = plan
  state_key = "frontdoor_transition"

  variables {
    retain_public_web           = true
    frontdoor_route_enabled     = true
    frontdoor_allowed_ip_ranges = ["192.0.2.0/24"]
    control_access_ip_ranges    = ["192.0.2.0/24"]
  }
}

run "transition_disable_plan" {
  command   = plan
  state_key = "frontdoor_transition"

  variables {
    enable_frontdoor        = false
    retain_public_web       = true
    frontdoor_route_enabled = false
  }

  assert {
    condition     = length(azurerm_cdn_frontdoor_profile.main) == 0 && length(azurerm_lb_rule.https) == 1
    error_message = "Removal must retain direct HTTPS."
  }
}

run "transition_disabled" {
  command   = apply
  state_key = "frontdoor_transition"

  variables {
    enable_frontdoor        = false
    retain_public_web       = true
    frontdoor_route_enabled = false
  }
}

run "transition_reenable_plan" {
  command   = plan
  state_key = "frontdoor_transition"

  variables {
    retain_public_web       = true
    frontdoor_route_enabled = false
  }

  assert {
    condition     = length(azurerm_cdn_frontdoor_profile.main) == 1 && length(azurerm_lb_rule.https) == 1
    error_message = "Recreation must retain direct HTTPS."
  }
}

run "transition_reenabled" {
  command   = apply
  state_key = "frontdoor_transition"

  variables {
    retain_public_web       = true
    frontdoor_route_enabled = false
  }
}

run "logging_disable_plan" {
  command   = plan
  state_key = "frontdoor_transition"

  variables {
    retain_public_web        = true
    enable_frontdoor_logging = false
  }
}

run "logging_disabled_apply" {
  command   = apply
  state_key = "frontdoor_transition"

  variables {
    retain_public_web        = true
    enable_frontdoor_logging = false
  }
}

run "logging_reenable_plan" {
  command   = plan
  state_key = "frontdoor_transition"

  variables {
    retain_public_web = true
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.frontdoor) == 1 && length(azurerm_log_analytics_workspace.frontdoor) == 1
    error_message = "Re-enabling logging must reconnect the retained workspace."
  }
}

run "workspace_retire_plan" {
  command   = plan
  state_key = "frontdoor_transition"

  variables {
    retain_public_web              = true
    enable_frontdoor_logging       = false
    retain_frontdoor_log_workspace = false
  }
}
