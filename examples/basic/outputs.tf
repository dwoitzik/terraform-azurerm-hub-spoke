output "hub_vnet_id" {
  description = "The ID of the Hub Virtual Network"
  value       = module.hub_spoke.hub_vnet_id
}

output "spoke1_vnet_id" {
  description = "The ID of the Spoke 1 Virtual Network"
  value       = module.hub_spoke.spoke1_vnet_id
}

output "spoke2_vnet_id" {
  description = "The ID of the Spoke 2 Virtual Network"
  value       = module.hub_spoke.spoke2_vnet_id
}
