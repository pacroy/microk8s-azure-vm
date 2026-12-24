variable "resource_group_name" {
  description = "Resource group name to provision all resources"
  type        = string
}

variable "http_access_rules" {
  description = "Ordered direct HTTP/HTTPS inbound rules, used only while retain_public_web is true. An empty list allows access from the Internet without WAF."
  type = list(object({
    name             = string
    source_ip_ranges = list(string)
  }))
  default  = []
  nullable = false

  validation {
    condition     = length(var.http_access_rules) <= 390
    error_message = "At most 390 HTTP/HTTPS rules can be specified."
  }

  validation {
    condition = (
      length(distinct([for rule in var.http_access_rules : try(lower(rule.name), "")])) == length(var.http_access_rules) &&
      alltrue([for rule in var.http_access_rules : try(
        can(regex("^[A-Za-z0-9]([A-Za-z0-9_.-]{0,78}[A-Za-z0-9_])?$", rule.name)) &&
        !contains(["allowcontrolfromazurecloud", "allowprivatelinkingress", "allowingresshealthprobe", "denyotherwebingress"], lower(rule.name)) &&
        length(rule.source_ip_ranges) > 0 &&
        alltrue([for range in rule.source_ip_ranges : length(trimspace(range)) > 0]),
        false
      )])
    )
    error_message = "HTTP/HTTPS rules must have unique valid names and at least one non-empty source IP range."
  }
}

variable "retain_public_web" {
  description = "Enable the direct public HTTP/HTTPS path. This bypasses WAF and is required when Front Door is disabled."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_frontdoor" {
  description = "Create Azure Front Door and its WAF. Disable only with the direct public web path enabled."
  type        = bool
  default     = true
  nullable    = false

  validation {
    condition     = var.enable_frontdoor || var.retain_public_web
    error_message = "Disabling Front Door requires retain_public_web = true so the application retains a public path."
  }
}

variable "application_hostname" {
  description = "Public application hostname used for Front Door and the origin certificate."
  type        = string

  validation {
    condition     = length(var.application_hostname) <= 64 && can(regex("^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$", var.application_hostname))
    error_message = "application_hostname must be a non-wildcard FQDN of at most 64 characters."
  }
}

variable "frontdoor_private_link_location" {
  description = "Azure region supported by Front Door Private Link, preferably near the origin. Defaults to southeastasia."
  type        = string
  default     = "southeastasia"

  validation {
    condition     = length(trimspace(var.frontdoor_private_link_location)) > 0
    error_message = "frontdoor_private_link_location must be a supported Azure region."
  }
}

variable "frontdoor_route_enabled" {
  description = "Create the custom-domain route and WAF association after validating domain ownership."
  type        = bool
  default     = false
}

variable "frontdoor_health_probe_path" {
  description = "Application path that returns HTTP 200 without authentication for an HTTPS GET."
  type        = string
  default     = "/"

  validation {
    condition     = startswith(var.frontdoor_health_probe_path, "/")
    error_message = "The health probe path must start with /."
  }
}

variable "waf_mode" {
  description = "Start in Detection; use Prevention only after reviewing and tuning expected application traffic."
  type        = string
  default     = "Detection"

  validation {
    condition     = contains(["Detection", "Prevention"], var.waf_mode)
    error_message = "waf_mode must be Detection or Prevention."
  }
}

variable "location" {
  description = "The location to provision all resources. Omit to use the same location as the resource group."
  type        = string
  default     = ""
}

variable "email" {
  description = "Email address for receiving notifications from Let's Encrypt. Default is `<random_id>@mailinator.com`."
  type        = string
  default     = ""
}

variable "suffix" {
  description = "Suffix of all resource names. Default is a 7-char random string."
  type        = string
  default     = ""
}

variable "admin_username" {
  description = "Admin username of the porvisioning VM."
  type        = string
  default     = "azureuser"
}

variable "address_space" {
  description = "Virtual network address space in CIDR range."
  type        = string
  default     = "172.16.0.0/16"
}

variable "size" {
  description = "Virtual machine size."
  type        = string
  default     = "Standard_D2s_v5"
}

variable "enable_cert_manager" {
  description = "Whether to install cert-manager and prepare the DNS-01 ClusterIssuer installer."
  type        = bool
  default     = true
}

variable "dns01_azure" {
  description = "Azure DNS identifiers and an existing Kubernetes Secret reference for DNS-01. Never include a client secret value."
  type = object({
    subscription_id     = string
    tenant_id           = string
    client_id           = string
    resource_group_name = string
    hosted_zone_name    = string
    secret_name         = string
    secret_key          = string
    environment         = optional(string)
  })
  default = null

  validation {
    condition = var.dns01_azure == null ? true : alltrue([
      for value in [
        var.dns01_azure.subscription_id,
        var.dns01_azure.tenant_id,
        var.dns01_azure.client_id,
        var.dns01_azure.resource_group_name,
        var.dns01_azure.hosted_zone_name,
        var.dns01_azure.secret_name,
        var.dns01_azure.secret_key
      ] : try(length(trimspace(value)) > 0, false)
    ]) && (var.dns01_azure.environment == null ? true : try(length(trimspace(var.dns01_azure.environment)) > 0, false))
    error_message = "Azure DNS identifiers and Secret name/key must be non-empty; environment must be non-empty when supplied."
  }
}
