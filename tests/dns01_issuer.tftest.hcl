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
mock_provider "random" {
  override_during = plan
  mock_resource "random_string" {
    defaults = { result = "test" }
  }
  mock_resource "random_integer" {
    defaults = { result = 22000 }
  }
}
mock_provider "tls" {}
mock_provider "azapi" {}

override_resource {
  target          = azurerm_public_ip.main
  override_during = plan
  values = {
    id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/publicIPAddresses/test"
    fqdn       = "test.example.com"
    ip_address = "192.0.2.1"
  }
}

variables {
  resource_group_name  = "test-rg"
  location             = "eastus"
  suffix               = "test"
  application_hostname = "bookstack.example.com"
  email                = "operator@example.com"
  dns01_azure = {
    subscription_id     = "subscription-id"
    tenant_id           = "tenant-id"
    client_id           = "client-id"
    resource_group_name = "dns-rg"
    hosted_zone_name    = "example.com"
    secret_name         = "azuredns-config"
    secret_key          = "client-secret"
  }
}

run "configured_dns01" {
  command = plan

  assert {
    condition = strcontains(data.cloudinit_config.init.part[0].content, base64encode(yamlencode({
      email = "operator@example.com"
      solver = {
        type = "dns01"
        dns01 = {
          provider = "azureDNS"
          azureDNS = {
            subscriptionID        = "subscription-id"
            tenantID              = "tenant-id"
            clientID              = "client-id"
            resourceGroupName     = "dns-rg"
            hostedZoneName        = "example.com"
            clientSecretSecretRef = { name = "azuredns-config", key = "client-secret" }
          }
        }
      }
    })))
    error_message = "Cloud-init must prepare the exact Azure DNS chart values without a credential value."
  }

  assert {
    condition = (
      strcontains(data.cloudinit_config.init.part[0].content, "get secret") &&
      strcontains(data.cloudinit_config.init.part[0].content, "--version 2.2.0 --reset-values --values") &&
      !strcontains(data.cloudinit_config.init.part[0].content, "helm3 install cluster-issuer")
    )
    error_message = "The pinned DNS-01 installer must check the Secret and remain operator-triggered."
  }
}

run "unconfigured_dns01" {
  command = plan

  variables {
    dns01_azure = null
  }

  assert {
    condition     = !strcontains(data.cloudinit_config.init.part[0].content, "/usr/local/sbin/install-dns01-issuer")
    error_message = "No installer or HTTP-01 issuer should be installed without DNS configuration."
  }
}

run "dns01_environment_override" {
  command = plan

  variables {
    dns01_azure = {
      subscription_id     = "subscription-id"
      tenant_id           = "tenant-id"
      client_id           = "client-id"
      resource_group_name = "dns-rg"
      hosted_zone_name    = "example.com"
      secret_name         = "azuredns-config"
      secret_key          = "client-secret"
      environment         = "AzureUSGovernment"
    }
  }

  assert {
    condition     = yamldecode(base64decode(regex("content: ([A-Za-z0-9+/=]+)", data.cloudinit_config.init.part[0].content)[0])).solver.dns01.azureDNS.environment == "AzureUSGovernment"
    error_message = "The Azure cloud environment must be passed to the chart when supplied."
  }
}

run "cert_manager_disabled" {
  command = plan

  variables {
    enable_cert_manager = false
  }

  assert {
    condition     = !strcontains(data.cloudinit_config.init.part[0].content, "/usr/local/sbin/install-dns01-issuer")
    error_message = "The issuer installer must not be prepared when cert-manager is disabled."
  }
}

run "empty_secret_key" {
  command = plan

  variables {
    dns01_azure = {
      subscription_id     = "subscription-id"
      tenant_id           = "tenant-id"
      client_id           = "client-id"
      resource_group_name = "dns-rg"
      hosted_zone_name    = "example.com"
      secret_name         = "azuredns-config"
      secret_key          = ""
    }
  }

  expect_failures = [var.dns01_azure]
}
