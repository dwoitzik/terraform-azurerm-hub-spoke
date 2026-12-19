variable "location" {
  type        = string
  description = "Azure Region for the deployment"
  default     = "westeurope"
}

variable "rg_name" {
  type        = string
  description = "Name of the Resource Group"
  default     = "rg-network-hub-spoke-base"
}

variable "hub_vnet_cidr" {
  type        = list(string)
  description = "CIDR block for the Hub VNet"
  default     = ["10.0.0.0/16"]
}

variable "spoke1_vnet_cidr" {
  type        = list(string)
  description = "CIDR block for Spoke 1 VNet"
  default     = ["10.1.0.0/16"]
}

variable "spoke2_vnet_cidr" {
  type        = list(string)
  description = "CIDR block for Spoke 2 VNet"
  default     = ["10.2.0.0/16"]
}

variable "environment" {
  type        = string
  description = "The environment name (e.g., dev, test, prod)."
}

variable "tags" {
  type        = map(string)
  description = "Standard tags to apply to all resources."
  default     = {}
}

variable "spoke1_subnet_cidr" {
  type        = list(string)
  description = "Address prefixes for the default subnet in Spoke 1"
  default     = ["10.1.1.0/24"]
}

variable "spoke2_subnet_cidr" {
  type        = list(string)
  description = "Address prefixes for the default subnet in Spoke 2"
  default     = ["10.2.1.0/24"]
}

variable "allow_vnet_inbound" {
  type        = bool
  description = "Keep the Allow-VNet-Inbound rule at priority 100 (0.2.x behaviour): every source covered by the VirtualNetwork service tag reaches the spoke subnets on every port. Set to false to replace it with an explicit load balancer probe allow and a Deny-VNet-Inbound rule, so that only the flows in inbound_allow_rules are admitted."
  default     = true
}

variable "inbound_allow_rules" {
  type = list(object({
    name                       = string
    priority                   = number
    protocol                   = string
    source_address_prefix      = string
    destination_port_range     = string
    destination_address_prefix = optional(string, "*")
  }))
  description = "Inbound allow rules for the spoke NSG. Priorities 101 to 4093 are free; 100 and 4094 to 4096 are used by the module. Only useful together with allow_vnet_inbound = false, otherwise the rule at priority 100 already admits all VNet traffic."
  default     = []

  validation {
    condition     = alltrue([for r in var.inbound_allow_rules : r.priority >= 101 && r.priority <= 4093])
    error_message = "inbound_allow_rules priorities must be between 101 and 4093."
  }

  validation {
    condition     = length(distinct([for r in var.inbound_allow_rules : r.priority])) == length(var.inbound_allow_rules)
    error_message = "inbound_allow_rules priorities must be unique."
  }
}

variable "log_analytics_workspace_id" {
  type        = string
  description = "Resource ID of a Log Analytics workspace. When set, the module sends the NSG resource logs (NetworkSecurityGroupEvent, NetworkSecurityGroupRuleCounter) to it. Default null: no diagnostic setting."
  default     = null
}
