terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.80.0"
    }
  }
}

resource "azurerm_cdn_frontdoor_firewall_policy" "main" {
  count = 1

  name                = "wafabcdefg"
  resource_group_name = "test-rg"
  sku_name            = "Premium_AzureFrontDoor"
  enabled             = true
  mode                = "Detection"

  managed_rule {
    type    = "Microsoft_DefaultRuleSet"
    version = "2.1"
    action  = "Block"
  }
}

output "firewall_policy_id" {
  value = azurerm_cdn_frontdoor_firewall_policy.main[0].id
}
