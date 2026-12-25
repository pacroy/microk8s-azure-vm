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
        ((length(var.control_access_ip_ranges) == 1 && var.control_access_ip_ranges[0] == "AzureCloud") ||
        !contains(["allowcontrolhealthprobe", "denyothercontrol"], lower(rule.name))) &&
        length(rule.source_ip_ranges) > 0 &&
        alltrue([for range in rule.source_ip_ranges : length(trimspace(range)) > 0]),
        false
      )])
    )
    error_message = "HTTP/HTTPS rules must have unique valid names and at least one non-empty source IP range."
  }

  validation {
    condition = (
      length(var.control_access_ip_ranges) + 3 +
      (length(var.control_access_ip_ranges) == 1 && try(var.control_access_ip_ranges[0] == "AzureCloud", false) ? 0 : 2) +
      (var.retain_public_web ? (length(var.http_access_rules) == 0 ? 1 : sum([for rule in var.http_access_rules : try(length(rule.source_ip_ranges), 0)])) : 0)
    ) <= 6000
    error_message = "The combined NSG source-prefix budget exceeds 6000: count control sources, active HTTP sources, and 3 fixed rules (plus 2 for custom control access)."
  }
}

variable "frontdoor_allowed_ip_ranges" {
  description = "Client socket IP addresses or CIDRs allowed by Front Door WAF. Empty disables the IP rule. Prevention mode is required to block."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = !var.frontdoor_allow_application_insights_availability || length(var.frontdoor_allowed_ip_ranges) <= 599
    error_message = "With the availability-test service tag enabled, frontdoor_allowed_ip_ranges must contain at most 599 entries."
  }

  validation {
    condition = length(var.frontdoor_allowed_ip_ranges) <= 600 && alltrue([
      for ip in var.frontdoor_allowed_ip_ranges : try(
        ip == trimspace(ip) &&
        can(cidrhost(strcontains(ip, "/") ? ip : "${ip}/${strcontains(ip, ":") ? 128 : 32}", 0)) &&
        (!strcontains(ip, ":") || strcontains(cidrhost("${split("/", ip)[0]}/128", 0), ":")),
        false
      )
    ])
    error_message = "frontdoor_allowed_ip_ranges must contain at most 600 valid IP addresses or CIDRs, without mapped IPv6 addresses, service tags, or whitespace."
  }

  validation {
    condition = length(var.frontdoor_allowed_ip_ranges) > 600 ? true : alltrue([
      for ranges in [[
        for ip in var.frontdoor_allowed_ip_ranges : try(
          strcontains(ip, ":") && !strcontains(cidrhost("${split("/", ip)[0]}/128", 0), ":") ? "" :
          "${cidrhost(strcontains(ip, "/") ? ip : "${ip}/${strcontains(ip, ":") ? 128 : 32}", 0)}/${strcontains(ip, "/") ? tonumber(split("/", ip)[1]) : strcontains(ip, ":") ? 128 : 32}",
          ""
        )
        ]] : length(distinct(ranges)) == length(ranges) && alltrue([
        for range_set in [toset(ranges)] : alltrue(flatten([
          for ip in ranges : [
            for prefix in range(try(tonumber(split("/", ip)[1]), 0)) :
            !contains(range_set, "${cidrhost("${split("/", ip)[0]}/${prefix}", 0)}/${prefix}")
          ]
        ]))
      ])
    ])
    error_message = "frontdoor_allowed_ip_ranges must not contain duplicate or overlapping addresses or CIDRs."
  }
}

variable "frontdoor_allow_application_insights_availability" {
  description = "Exempt Application Insights availability test service IPs from the Front Door socket IP block rule. This is not authentication."
  type        = bool
  default     = false
  nullable    = false
}

variable "control_access_ip_ranges" {
  description = "Sources allowed to SSH and the Kubernetes API: AzureCloud alone, or a non-empty list of IPv4 addresses/CIDRs."
  type        = list(string)
  default     = ["AzureCloud"]
  nullable    = false

  validation {
    condition = length(var.control_access_ip_ranges) > 0 && length(var.control_access_ip_ranges) <= 6000 && (
      (length(var.control_access_ip_ranges) == 1 && try(var.control_access_ip_ranges[0] == "AzureCloud", false)) ||
      alltrue([for ip in var.control_access_ip_ranges : try(
        ip == trimspace(ip) && !strcontains(ip, ":") &&
        can(cidrhost(strcontains(ip, "/") ? ip : "${ip}/32", 0)),
        false
      )])
    )
    error_message = "control_access_ip_ranges must be AzureCloud alone or 1 to 6000 IPv4 addresses or CIDRs."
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

variable "enable_frontdoor_logging" {
  description = "Send Front Door access and WAF logs to the dedicated Log Analytics workspace when Front Door is enabled."
  type        = bool
  default     = true
  nullable    = false
}

variable "retain_frontdoor_log_workspace" {
  description = "Manage the dedicated log workspace independently of Front Door; setting false plans its deletion and loss of retained logs."
  type        = bool
  default     = true
  nullable    = false

  validation {
    condition     = var.retain_frontdoor_log_workspace || !var.enable_frontdoor || !var.enable_frontdoor_logging
    error_message = "The log workspace is required when both Front Door and its logging are enabled."
  }
}

variable "frontdoor_log_retention_days" {
  description = "Log Analytics workspace default retention in days."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.frontdoor_log_retention_days == floor(var.frontdoor_log_retention_days) && var.frontdoor_log_retention_days >= 30 && var.frontdoor_log_retention_days <= 730
    error_message = "frontdoor_log_retention_days must be a whole number between 30 and 730."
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
