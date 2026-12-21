variable "resource_group_name" {
  description = "Resource group name to provision all resources"
  type        = string
}

variable "http_access_rules" {
  description = "Ordered HTTP/HTTPS inbound rules. An empty list allows access from the Internet."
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
        lower(rule.name) != "allowcontrolfromazurecloud" &&
        length(rule.source_ip_ranges) > 0 &&
        alltrue([for range in rule.source_ip_ranges : length(trimspace(range)) > 0]),
        false
      )])
    )
    error_message = "HTTP/HTTPS rules must have unique valid names and at least one non-empty source IP range."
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

variable "allow_kubectl_from_azurecloud" {
  description = "Whether to add an inbound rule to allow kubectl from AzureCloud when connecting from GitHub Actions or Azure Pipelines."
  type        = bool
  default     = true
}

variable "enable_cert_manager" {
  description = "Whether to install cert-manager and Let's Encrypt cluster issuer."
  type        = bool
  default     = true
}