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

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
    Project     = "Hub-and-Spoke-Base"
    Owner       = "Infrastructure Team"
  }
}
