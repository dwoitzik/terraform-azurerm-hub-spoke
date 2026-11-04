# ==========================================
# Enterprise Private DNS Zones (Hub)
# ==========================================

variable "private_dns_zones" {
  type        = list(string)
  description = "List of Private DNS Zones to create in the Hub"
  default = [
    "privatelink.blob.core.windows.net",
    "privatelink.database.windows.net",
    "privatelink.vaultcore.azure.net",
    "privatelink.azurecr.io"
  ]
}

resource "azurerm_private_dns_zone" "enterprise_zones" {
  for_each            = toset(var.private_dns_zones)
  name                = each.key
  resource_group_name = azurerm_resource_group.rg.name

  tags = var.tags

  # DINE Bypass: Prevents Azure Policy from overriding Terraform State
  lifecycle {
    ignore_changes = [
      tags["hidden-title"],
      tags["CreatedByPolicy"]
    ]
  }
}

resource "azurerm_private_dns_zone_virtual_network_link" "hub_links" {
  for_each              = azurerm_private_dns_zone.enterprise_zones
  name                  = "link-to-hub-${each.value.name}"
  resource_group_name   = azurerm_resource_group.rg.name
  private_dns_zone_name = each.value.name
  virtual_network_id    = azurerm_virtual_network.hub.id

  # Ensure the link doesn't get destroyed if policy enforces it
  lifecycle {
    ignore_changes = [
      tags
    ]
  }
}

# Spokes use Azure-provided DNS (168.63.129.16) inside their own VNet, and a
# Private DNS zone only answers VNets it is linked to. Peering does not carry
# zone links across, so without these links a workload in a spoke resolves a
# Private Endpoint FQDN to its public IP. Swap these for a Private DNS Resolver
# in the hub once spokes point their dns_servers at it.
locals {
  spoke_vnets = {
    spoke1 = azurerm_virtual_network.spoke1.id
    spoke2 = azurerm_virtual_network.spoke2.id
  }

  spoke_zone_links = {
    for pair in setproduct(keys(local.spoke_vnets), var.private_dns_zones) :
    "${pair[0]}-${pair[1]}" => {
      vnet_id = local.spoke_vnets[pair[0]]
      spoke   = pair[0]
      zone    = pair[1]
    }
  }
}

resource "azurerm_private_dns_zone_virtual_network_link" "spoke_links" {
  for_each              = local.spoke_zone_links
  name                  = "link-to-${each.value.spoke}-${each.value.zone}"
  resource_group_name   = azurerm_resource_group.rg.name
  private_dns_zone_name = azurerm_private_dns_zone.enterprise_zones[each.value.zone].name
  virtual_network_id    = each.value.vnet_id

  lifecycle {
    ignore_changes = [
      tags
    ]
  }
}
