terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.80.0"
    }
  }
  required_version = "~> 1.15"
}

provider "azurerm" {
  features {}
}

resource "azurerm_cdn_frontdoor_profile" "main" {
  name                = "afd-test"
  resource_group_name = "test-rg"
  sku_name            = "Premium_AzureFrontDoor"
}

resource "azurerm_cdn_frontdoor_endpoint" "main" {
  name                     = "afd-abcdefg"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id
}

resource "azurerm_cdn_frontdoor_origin_group" "main" {
  name                     = "private-ingress"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id
  session_affinity_enabled = false

  health_probe {
    interval_in_seconds = 60
    path                = "/"
    protocol            = "Https"
    request_type        = "GET"
  }

  load_balancing {}
}

resource "azurerm_cdn_frontdoor_origin" "main" {
  name                           = "private-ingress"
  cdn_frontdoor_origin_group_id  = azurerm_cdn_frontdoor_origin_group.main.id
  host_name                      = "bookstack.example.com"
  origin_host_header             = "bookstack.example.com"
  certificate_name_check_enabled = true
  https_port                     = 443

  private_link {
    location               = "southeastasia"
    private_link_target_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test-rg/providers/Microsoft.Network/privateLinkServices/test"
  }
}

resource "azurerm_cdn_frontdoor_custom_domain" "main" {
  name                     = "application"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id
  host_name                = "bookstack.example.com"

  tls {
    certificate_type = "ManagedCertificate"
    minimum_version  = "TLS12"
  }
}

resource "azurerm_cdn_frontdoor_firewall_policy" "main" {
  name                = "wafabcdefg"
  resource_group_name = "test-rg"
  sku_name            = azurerm_cdn_frontdoor_profile.main.sku_name
  enabled             = true
  mode                = "Detection"

  managed_rule {
    type    = "Microsoft_DefaultRuleSet"
    version = "2.1"
    action  = "Block"
  }
}

resource "azurerm_cdn_frontdoor_security_policy" "main" {
  count = 1

  name                     = "application"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id

  security_policies {
    firewall {
      cdn_frontdoor_firewall_policy_id = azurerm_cdn_frontdoor_firewall_policy.main.id
      association {
        domain {
          cdn_frontdoor_domain_id = azurerm_cdn_frontdoor_custom_domain.main.id
        }
        patterns_to_match = ["/*"]
      }
    }
  }
}

resource "azurerm_cdn_frontdoor_route" "main" {
  count = 1

  name                            = "application"
  cdn_frontdoor_endpoint_id       = azurerm_cdn_frontdoor_endpoint.main.id
  cdn_frontdoor_origin_group_id   = azurerm_cdn_frontdoor_origin_group.main.id
  cdn_frontdoor_origin_ids        = [azurerm_cdn_frontdoor_origin.main.id]
  cdn_frontdoor_custom_domain_ids = [azurerm_cdn_frontdoor_custom_domain.main.id]
  patterns_to_match               = ["/*"]
  supported_protocols             = ["Http", "Https"]
  forwarding_protocol             = "HttpsOnly"
  https_redirect_enabled          = true
  link_to_default_domain          = false
}

resource "azurerm_cdn_frontdoor_custom_domain_association" "main" {
  count = 1

  cdn_frontdoor_custom_domain_id = azurerm_cdn_frontdoor_custom_domain.main.id
  cdn_frontdoor_route_ids        = [azurerm_cdn_frontdoor_route.main[0].id]
}

output "profile_id" {
  value = azurerm_cdn_frontdoor_profile.main.id
}

output "endpoint_id" {
  value = azurerm_cdn_frontdoor_endpoint.main.id
}

output "origin_group_id" {
  value = azurerm_cdn_frontdoor_origin_group.main.id
}

output "origin_id" {
  value = azurerm_cdn_frontdoor_origin.main.id
}

output "custom_domain_id" {
  value = azurerm_cdn_frontdoor_custom_domain.main.id
}

output "firewall_policy_id" {
  value = azurerm_cdn_frontdoor_firewall_policy.main.id
}

output "security_policy_id" {
  value = azurerm_cdn_frontdoor_security_policy.main[0].id
}

output "route_id" {
  value = azurerm_cdn_frontdoor_route.main[0].id
}

output "association_id" {
  value = azurerm_cdn_frontdoor_custom_domain_association.main[0].id
}
