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

run "defaults" {
  command = plan

  assert {
    condition = (
      length(azurerm_cdn_frontdoor_firewall_policy.main[0].custom_rule) == 0 &&
      azurerm_cdn_frontdoor_firewall_policy.main[0].mode == "Detection" &&
      one([for r in azurerm_network_security_group.default.security_rule : r if r.name == "AllowControlFromAzureCloud"]).source_address_prefix == "AzureCloud" &&
      length([for r in azurerm_network_security_group.default.security_rule : r if r.name == "DenyOtherControl"]) == 0
    )
    error_message = "Defaults must preserve the existing WAF and control access."
  }
}

run "restricted" {
  command = plan
  variables {
    frontdoor_allowed_ip_ranges = ["192.0.2.0/24", "2001:db8::/32", "198.51.100.1"]
    control_access_ip_ranges    = ["192.0.2.0/24", "198.51.100.1"]
    retain_public_web           = true
    http_access_rules           = [{ name = "Office", source_ip_ranges = ["192.0.2.0/24"] }]
    waf_mode                    = "Prevention"
  }

  assert {
    condition = (
      one(azurerm_cdn_frontdoor_firewall_policy.main[0].custom_rule).action == "Block" &&
      one(one(azurerm_cdn_frontdoor_firewall_policy.main[0].custom_rule).match_condition).match_variable == "SocketAddr" &&
      one(one(azurerm_cdn_frontdoor_firewall_policy.main[0].custom_rule).match_condition).operator == "IPMatch" &&
      one(one(azurerm_cdn_frontdoor_firewall_policy.main[0].custom_rule).match_condition).negation_condition &&
      length(one(one(azurerm_cdn_frontdoor_firewall_policy.main[0].custom_rule).match_condition).match_values) == 3 &&
      length(azurerm_cdn_frontdoor_firewall_policy.main[0].managed_rule) == 1
    )
    error_message = "The WAF must block nonmatching socket IPs while retaining managed rules."
  }
  assert {
    condition = (
      length(one([for r in azurerm_network_security_group.default.security_rule : r if r.name == "AllowControlFromAzureCloud"]).source_address_prefixes) == 2 &&
      one([for r in azurerm_network_security_group.default.security_rule : r if r.name == "DenyOtherControl"]).priority == 130 &&
      one([for r in azurerm_network_security_group.default.security_rule : r if r.name == "DenyOtherControl"]).access == "Deny" &&
      one([for r in azurerm_network_security_group.default.security_rule : r if r.name == "AllowControlHealthProbe"]).source_address_prefix == "AzureLoadBalancer" &&
      one([for r in azurerm_network_security_group.default.security_rule : r if r.name == "Office"]).priority == 200
    )
    error_message = "Custom control sources must not affect web rules or load balancer probes."
  }
}

run "frontdoor_disabled" {
  command = plan
  variables {
    enable_frontdoor            = false
    retain_public_web           = true
    frontdoor_allowed_ip_ranges = ["192.0.2.0/24"]
    control_access_ip_ranges    = ["203.0.113.1"]
  }
  assert {
    condition = (
      length(azurerm_cdn_frontdoor_firewall_policy.main) == 0 &&
      one([for r in azurerm_network_security_group.default.security_rule : r if r.name == "AllowHTTPsFromInternet"]).source_address_prefix == "Internet" &&
      one([for r in azurerm_network_security_group.default.security_rule : r if r.name == "AllowControlFromAzureCloud"]).source_address_prefix == "203.0.113.1"
    )
    error_message = "The WAF list must not alter direct web access when Front Door is disabled."
  }
}

run "invalid_frontdoor_range" {
  command = plan
  variables {
    frontdoor_allowed_ip_ranges = ["AzureCloud"]
  }
  expect_failures = [var.frontdoor_allowed_ip_ranges]
}

run "overlapping_frontdoor_ranges" {
  command = plan
  variables {
    frontdoor_allowed_ip_ranges = ["192.0.2.0/24", "192.0.2.1"]
  }
  expect_failures = [var.frontdoor_allowed_ip_ranges]
}

run "overlapping_ipv6_ranges" {
  command = plan
  variables {
    frontdoor_allowed_ip_ranges = ["2001:db8::/32", "2001:db8::1"]
  }
  expect_failures = [var.frontdoor_allowed_ip_ranges]
}

run "mapped_ipv6_address" {
  command = plan
  variables {
    frontdoor_allowed_ip_ranges = ["::ffff:192.0.2.1"]
  }
  expect_failures = [var.frontdoor_allowed_ip_ranges]
}

run "mapped_ipv6_cidr" {
  command = plan
  variables {
    frontdoor_allowed_ip_ranges = ["::ffff:c000:201/120"]
  }
  expect_failures = [var.frontdoor_allowed_ip_ranges]
}

run "maximum_frontdoor_ranges" {
  command = plan
  variables {
    frontdoor_allowed_ip_ranges = [for i in range(600) : "10.${floor(i / 256)}.${i % 256}.0/24"]
  }
  assert {
    condition     = length(one(one(azurerm_cdn_frontdoor_firewall_policy.main[0].custom_rule).match_condition).match_values) == 600
    error_message = "The maximum supported WAF list must be accepted."
  }
}

run "too_many_frontdoor_ranges" {
  command = plan
  variables {
    frontdoor_allowed_ip_ranges = [for i in range(601) : "192.0.2.1"]
  }
  expect_failures = [var.frontdoor_allowed_ip_ranges]
}

run "empty_control_ranges" {
  command = plan
  variables {
    control_access_ip_ranges = []
  }
  expect_failures = [var.control_access_ip_ranges]
}

run "invalid_control_ranges" {
  command = plan
  variables {
    control_access_ip_ranges = ["192.0.2.0/33"]
  }
  expect_failures = [var.control_access_ip_ranges]
}

run "mixed_control_service_tag" {
  command = plan
  variables {
    control_access_ip_ranges = ["AzureCloud", "192.0.2.1"]
  }
  expect_failures = [var.control_access_ip_ranges]
}

run "legacy_web_rule_name" {
  command = plan
  variables {
    retain_public_web = true
    http_access_rules = [{ name = "DenyOtherControl", source_ip_ranges = ["192.0.2.0/24"] }]
  }
}

run "conflicting_web_rule_name" {
  command = plan
  variables {
    retain_public_web        = true
    control_access_ip_ranges = ["192.0.2.0/24"]
    http_access_rules        = [{ name = "DenyOtherControl", source_ip_ranges = ["192.0.2.0/24"] }]
  }
  expect_failures = [var.http_access_rules]
}

run "source_budget_at_limit" {
  command = plan
  variables {
    control_access_ip_ranges = flatten([
      for i in range(6) : [for j in range(i == 5 ? 994 : 1000) : "10.${i}.${floor(j / 256)}.${j % 256}"]
    ])
    retain_public_web = true
    http_access_rules = [{ name = "Office", source_ip_ranges = ["192.0.2.0/24"] }]
  }
}

run "source_budget_exceeded_by_web" {
  command = plan
  variables {
    control_access_ip_ranges = flatten([
      for i in range(6) : [for j in range(i == 5 ? 995 : 1000) : "10.${i}.${floor(j / 256)}.${j % 256}"]
    ])
    retain_public_web = true
    http_access_rules = [{ name = "Office", source_ip_ranges = ["192.0.2.0/24"] }]
  }
  expect_failures = [var.http_access_rules]
}

run "source_budget_ignores_inactive_web" {
  command = plan
  variables {
    control_access_ip_ranges = flatten([
      for i in range(6) : [for j in range(i == 5 ? 995 : 1000) : "10.${i}.${floor(j / 256)}.${j % 256}"]
    ])
    retain_public_web = false
    http_access_rules = [{ name = "Office", source_ip_ranges = ["192.0.2.0/24"] }]
  }
}

