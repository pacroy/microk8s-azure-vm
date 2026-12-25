moved {
  from = azurerm_cdn_frontdoor_profile.main
  to   = azurerm_cdn_frontdoor_profile.main[0]
}

moved {
  from = azurerm_cdn_frontdoor_endpoint.main
  to   = azurerm_cdn_frontdoor_endpoint.main[0]
}

moved {
  from = azurerm_cdn_frontdoor_origin_group.main
  to   = azurerm_cdn_frontdoor_origin_group.main[0]
}

moved {
  from = azurerm_cdn_frontdoor_origin.main
  to   = azurerm_cdn_frontdoor_origin.main[0]
}

moved {
  from = azurerm_cdn_frontdoor_custom_domain.main
  to   = azurerm_cdn_frontdoor_custom_domain.main[0]
}

moved {
  from = azurerm_cdn_frontdoor_firewall_policy.main
  to   = azurerm_cdn_frontdoor_firewall_policy.main[0]
}

moved {
  from = azurerm_cdn_frontdoor_firewall_policy.main[0]
  to   = azapi_resource.frontdoor_firewall_policy[0]
}

resource "azurerm_cdn_frontdoor_profile" "main" {
  count = var.enable_frontdoor ? 1 : 0

  name                = "afd-${local.suffix}"
  resource_group_name = local.resource_group_name
  sku_name            = "Premium_AzureFrontDoor"

  depends_on = [azurerm_private_link_service.ingress]
}

resource "azurerm_log_analytics_workspace" "frontdoor" {
  count = var.retain_frontdoor_log_workspace ? 1 : 0

  name                = "law-${local.suffix}"
  resource_group_name = local.resource_group_name
  location            = local.location
  sku                 = "PerGB2018"
  retention_in_days   = var.frontdoor_log_retention_days
}

resource "azurerm_monitor_diagnostic_setting" "frontdoor" {
  count = var.enable_frontdoor && var.enable_frontdoor_logging && var.retain_frontdoor_log_workspace ? 1 : 0

  name                           = "frontdoor-logs"
  target_resource_id             = azurerm_cdn_frontdoor_profile.main[0].id
  log_analytics_workspace_id     = azurerm_log_analytics_workspace.frontdoor[0].id
  log_analytics_destination_type = "AzureDiagnostics"

  enabled_log {
    category = "FrontDoorAccessLog"
  }

  enabled_log {
    category = "FrontDoorWebApplicationFirewallLog"
  }
}

resource "azurerm_cdn_frontdoor_endpoint" "main" {
  count = var.enable_frontdoor ? 1 : 0

  name                     = "afd-${local.random_id}"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main[0].id
}

resource "azurerm_cdn_frontdoor_origin_group" "main" {
  count = var.enable_frontdoor ? 1 : 0

  name                     = "private-ingress"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main[0].id
  session_affinity_enabled = false

  health_probe {
    interval_in_seconds = 60
    path                = var.frontdoor_health_probe_path
    protocol            = "Https"
    request_type        = "GET"
  }

  load_balancing {}
}

resource "azurerm_cdn_frontdoor_origin" "main" {
  count = var.enable_frontdoor ? 1 : 0

  name                           = "private-ingress"
  cdn_frontdoor_origin_group_id  = azurerm_cdn_frontdoor_origin_group.main[0].id
  host_name                      = var.application_hostname
  origin_host_header             = var.application_hostname
  certificate_name_check_enabled = true
  https_port                     = 443

  private_link {
    location               = var.frontdoor_private_link_location
    private_link_target_id = azurerm_private_link_service.ingress.id
  }

  depends_on = [azurerm_private_link_service.ingress]
}

resource "azurerm_cdn_frontdoor_custom_domain" "main" {
  count = var.enable_frontdoor ? 1 : 0

  name                     = "application"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main[0].id
  host_name                = var.application_hostname

  tls {
    certificate_type = "ManagedCertificate"
    minimum_version  = "TLS12"
  }
}

resource "azapi_resource" "frontdoor_firewall_policy" {
  count = var.enable_frontdoor ? 1 : 0

  type      = "Microsoft.Network/frontDoorWebApplicationFirewallPolicies@2025-11-01"
  name      = "waf${local.random_id}"
  parent_id = data.azurerm_resource_group.main.id
  location  = "global"

  body = {
    sku = {
      name = azurerm_cdn_frontdoor_profile.main[0].sku_name
    }
    properties = {
      policySettings = {
        enabledState                           = "Enabled"
        mode                                   = var.waf_mode
        requestBodyCheck                       = "Enabled"
        captchaExpirationInMinutes             = 30
        javascriptChallengeExpirationInMinutes = 30
      }
      customRules = {
        rules = length(var.frontdoor_allowed_ip_ranges) == 0 ? [] : [{
          name                       = "BlockOutsideAllowedIPs"
          enabledState               = "Enabled"
          priority                   = 1
          ruleType                   = "MatchRule"
          action                     = "Block"
          rateLimitDurationInMinutes = 1
          rateLimitThreshold         = 10
          matchConditions = concat([{
            matchVariable   = "SocketAddr"
            operator        = "IPMatch"
            negateCondition = true
            matchValue      = var.frontdoor_allowed_ip_ranges
            }], var.frontdoor_allow_application_insights_availability ? [{
            matchVariable   = "SocketAddr"
            operator        = "ServiceTagMatch"
            negateCondition = true
            matchValue      = ["ApplicationInsightsAvailability"]
          }] : [])
        }]
      }
      managedRules = {
        managedRuleSets = [{
          ruleSetType    = "Microsoft_DefaultRuleSet"
          ruleSetVersion = "2.1"
          ruleSetAction  = "Block"
        }]
      }
    }
  }
}

resource "azurerm_cdn_frontdoor_security_policy" "main" {
  count = var.enable_frontdoor && var.frontdoor_route_enabled ? 1 : 0

  name                     = "application"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main[0].id

  security_policies {
    firewall {
      cdn_frontdoor_firewall_policy_id = azapi_resource.frontdoor_firewall_policy[0].id
      association {
        domain {
          cdn_frontdoor_domain_id = azurerm_cdn_frontdoor_custom_domain.main[0].id
        }
        patterns_to_match = ["/*"]
      }
    }
  }
}

resource "azurerm_cdn_frontdoor_route" "main" {
  count = var.enable_frontdoor && var.frontdoor_route_enabled ? 1 : 0

  name                            = "application"
  cdn_frontdoor_endpoint_id       = azurerm_cdn_frontdoor_endpoint.main[0].id
  cdn_frontdoor_origin_group_id   = azurerm_cdn_frontdoor_origin_group.main[0].id
  cdn_frontdoor_origin_ids        = [azurerm_cdn_frontdoor_origin.main[0].id]
  cdn_frontdoor_custom_domain_ids = [azurerm_cdn_frontdoor_custom_domain.main[0].id]
  patterns_to_match               = ["/*"]
  supported_protocols             = ["Http", "Https"]
  forwarding_protocol             = "HttpsOnly"
  https_redirect_enabled          = true
  link_to_default_domain          = false

  depends_on = [azurerm_cdn_frontdoor_security_policy.main]
}

resource "azurerm_cdn_frontdoor_custom_domain_association" "main" {
  count = var.enable_frontdoor && var.frontdoor_route_enabled ? 1 : 0

  cdn_frontdoor_custom_domain_id = azurerm_cdn_frontdoor_custom_domain.main[0].id
  cdn_frontdoor_route_ids        = [azurerm_cdn_frontdoor_route.main[0].id]
}
