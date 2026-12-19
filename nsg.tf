# ==========================================
# Spoke Network Security Group (NSG)
# ==========================================

# The resource address and the Azure name still say "zero trust" so that
# upgrading does not replace the NSG. With the default inputs this NSG is not
# zero trust: Allow-VNet-Inbound admits everything the VirtualNetwork service
# tag covers (own VNet, peered VNets, connected on-premises ranges) on every
# port. Set allow_vnet_inbound = false and list the flows you need in
# inbound_allow_rules to turn it into an allow-list.
resource "azurerm_network_security_group" "zero_trust" {
  name                = "nsg-zero-trust-${var.environment}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags

  # Default (0.2.x behaviour): repeats Azure's default rule 65000 at the
  # first priority Azure allows, so nothing can be placed in front of it.
  dynamic "security_rule" {
    for_each = var.allow_vnet_inbound ? [1] : []
    content {
      name                       = "Allow-VNet-Inbound"
      priority                   = 100
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "VirtualNetwork"
    }
  }

  dynamic "security_rule" {
    for_each = var.inbound_allow_rules
    content {
      name                       = security_rule.value.name
      priority                   = security_rule.value.priority
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = security_rule.value.protocol
      source_port_range          = "*"
      destination_port_range     = security_rule.value.destination_port_range
      source_address_prefix      = security_rule.value.source_address_prefix
      destination_address_prefix = security_rule.value.destination_address_prefix
    }
  }

  # Allow-list mode. The VirtualNetwork tag includes the virtual IP of the
  # host that load balancer health probes come from, so the probes are
  # allowed explicitly before VNet traffic is denied. Without the deny rule,
  # Azure's default rule 65000 would still admit all VNet traffic.
  dynamic "security_rule" {
    for_each = var.allow_vnet_inbound ? [] : [1]
    content {
      name                       = "Allow-AzureLoadBalancer-Inbound"
      priority                   = 4094
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "AzureLoadBalancer"
      destination_address_prefix = "*"
    }
  }

  dynamic "security_rule" {
    for_each = var.allow_vnet_inbound ? [] : [1]
    content {
      name                       = "Deny-VNet-Inbound"
      priority                   = 4095
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "*"
    }
  }

  # Changes nothing about behaviour (Azure's DenyAllInbound at 65500 drops
  # the same traffic). It makes the intent visible in code and rule exports.
  security_rule {
    name                       = "Deny-Internet-Inbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
}

# Opt-in: NSG resource logs (rule events and rule counters). These are not
# flow logs; see README.
resource "azurerm_monitor_diagnostic_setting" "nsg" {
  count = var.log_analytics_workspace_id == null ? 0 : 1

  name                       = "diag-nsg-${var.environment}"
  target_resource_id         = azurerm_network_security_group.zero_trust.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "NetworkSecurityGroupEvent"
  }

  enabled_log {
    category = "NetworkSecurityGroupRuleCounter"
  }
}

# ==========================================
# Subnets & NSG Associations
# ==========================================


resource "azurerm_subnet" "spoke1_default" {
  name                 = "snet-default"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.spoke1.name
  address_prefixes     = var.spoke1_subnet_cidr
}


resource "azurerm_subnet" "spoke2_default" {
  name                 = "snet-default"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.spoke2.name
  address_prefixes     = var.spoke2_subnet_cidr
}


resource "azurerm_subnet_network_security_group_association" "spoke1_nsg_bind" {
  subnet_id                 = azurerm_subnet.spoke1_default.id
  network_security_group_id = azurerm_network_security_group.zero_trust.id
}


resource "azurerm_subnet_network_security_group_association" "spoke2_nsg_bind" {
  subnet_id                 = azurerm_subnet.spoke2_default.id
  network_security_group_id = azurerm_network_security_group.zero_trust.id

}
