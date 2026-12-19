provider "azurerm" {
  features {}
}

module "hub_spoke" {
  source = "../../"

  location    = "westeurope"
  rg_name     = "rg-network-hub-spoke-base"
  environment = "dev"

  hub_vnet_cidr    = ["10.0.0.0/16"]
  spoke1_vnet_cidr = ["10.1.0.0/16"]
  spoke2_vnet_cidr = ["10.2.0.0/16"]

  # Allow-list mode: only HTTPS from the hub reaches the spoke subnets.
  # Leave both inputs out to keep the 0.2.x behaviour (all VNet traffic allowed).
  allow_vnet_inbound = false
  inbound_allow_rules = [
    {
      name                   = "Allow-Hub-HTTPS"
      priority               = 200
      protocol               = "Tcp"
      source_address_prefix  = "10.0.0.0/16"
      destination_port_range = "443"
    },
  ]

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
    Project     = "Hub-and-Spoke-Base"
    Owner       = "Infrastructure Team"
  }
}
