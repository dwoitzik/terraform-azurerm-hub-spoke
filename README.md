# Azure Hub & Spoke Network Architecture

[![Terraform Registry](https://img.shields.io/badge/registry-dwoitzik%2Fhub--spoke-844FBA?logo=terraform)](https://registry.terraform.io/modules/dwoitzik/hub-spoke/azurerm/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.txt)
[![CI](https://github.com/dwoitzik/terraform-azurerm-hub-spoke/actions/workflows/tf-linter.yml/badge.svg)](https://github.com/dwoitzik/terraform-azurerm-hub-spoke/actions/workflows/tf-linter.yml)

> **Status: pre-1.0.** CI runs `terraform fmt`, `validate`, and `tflint` on every push, but this has never been through `terraform plan`/`apply` against a real Azure subscription. That proves syntax, not that it works. Reaching 1.0 needs a real plan-and-apply pass, which needs the operator (an Azure subscription, credentials, and someone watching the apply).

A clean Infrastructure as Code (IaC) template to deploy a standard Hub-and-Spoke network topology in Microsoft Azure using Terraform.

This repository provides the foundational network components, establishing isolated Spoke VNets connected via bidirectional VNet peering to a central Hub.

```
                        ┌─────────────────┐
                        │   vnet-hub      │
                        │  (Shared Svcs)  │
                        └────────┬────────┘
                    ┌────────────┴────────────┐
                    │    VNet Peering (↔)     │
           ┌────────┴────────┐       ┌────────┴────────┐
           │  vnet-spoke-01  │       │  vnet-spoke-02  │
           │  (Workload A)   │       │  (Workload B)   │
           └─────────────────┘       └─────────────────┘
```

## Features

- **Centralized Hub**: Dedicated Virtual Network for shared services (Firewall, DNS, Bastion)
- **Isolated Spokes**: Two pre-configured Spoke VNets for workload segmentation
- **Bidirectional Peering**: Automated Hub ↔ Spoke peerings with forwarded traffic enabled
- **`allow_forwarded_traffic = true`**: Hub-routed traffic works without extra peering settings
- **Zero-Trust NSGs**: Pre-hardened, audit-ready subnet-level traffic controls on every spoke
- **Centralized Private DNS Zones**: Private Endpoint DNS resolution for the hub and both spokes (each zone is linked to every VNet), with a DINE-policy-safe `lifecycle.ignore_changes` block so Terraform state doesn't fight Azure Policy remediation
- **Clean variable structure**: Customize via module inputs without touching core logic

## Prerequisites

- Terraform `>= 1.5.0`
- Azure CLI (`az login`)
- An active Azure Subscription
- Contributor rights on the target Subscription or Resource Group

## Usage

The module does not configure the `azurerm` provider itself. Declare the provider in your root module and the module picks it up:

```hcl
provider "azurerm" {
  features {}
}

module "hub_spoke" {
  source  = "dwoitzik/hub-spoke/azurerm"
  version = "~> 0.2"

  environment = "dev"
  location    = "westeurope"
  rg_name     = "rg-network-core"

  hub_vnet_cidr    = ["10.0.0.0/16"]
  spoke1_vnet_cidr = ["10.1.0.0/16"]
  spoke2_vnet_cidr = ["10.2.0.0/16"]

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}
```

Then deploy as usual:

```bash
terraform init
terraform plan
terraform apply
```

A complete, runnable configuration lives in [`examples/basic`](examples/basic).

## Upgrading from 0.1.x

0.1.x kept the module code in a `terraform/` subdirectory and shipped its own `provider "azurerm"` block. Both changed:

- **Source path**: the module now lives at the repository root. Replace `source = "github.com/dwoitzik/terraform-azurerm-hub-spoke//terraform?ref=v0.1.0"` with the registry source above (or `github.com/dwoitzik/terraform-azurerm-hub-spoke?ref=<tag>` without the `//terraform` suffix).
- **Provider configuration**: the module no longer contains a `provider "azurerm"` block. Configure `provider "azurerm" { features {} }` in the calling root module. This also makes `count`, `for_each` and `depends_on` usable on the module block.

Resource addresses inside the module are unchanged, so no `moved` blocks or state surgery are needed.

## Repository Structure

```
.
├── main.tf                  # Resource group, VNets & peerings
├── nsg.tf                   # Zero-Trust NSGs & spoke subnets
├── dns.tf                   # Centralized Private DNS zones
├── variables.tf             # Input variable definitions
├── outputs.tf               # VNet IDs
├── versions.tf              # Terraform & provider version constraints
├── examples/
│   └── basic/               # Minimal caller with provider block
├── .terraform-docs.yml      # Regenerates the Inputs/Outputs section below
└── README.md
```

## Known Limitations

This template deliberately keeps scope minimal:

- No Azure Firewall: traffic between Spokes is not inspected (pair with [terraform-azurerm-firewall-forced-tunneling](https://github.com/dwoitzik/terraform-azurerm-firewall-forced-tunneling) for that)
- `use_remote_gateways` is not set, so VPN/ExpressRoute traffic will not route through a Hub Gateway by default

---

## Write-up

Read the full technical breakdown (Zero-Trust NSGs, DINE-policy bypass logic, centralized Private DNS):

**[Hub & Spoke with Zero-Trust NSGs and Private DNS →](https://woitzik.dev/blog/azure-terraform-hub-spoke-zero-trust/)**

Regulated environments (ISO 27001, NIS2, KRITIS) tend to hit the same three walls: centralized Private DNS zones fighting Azure Policy's `DeployIfNotExists` remediation, DINE-policy state drift, and subnet-level NSGs that actually hold up in an audit. All three are included here, not bolted on separately.

---

## Module Reference

Generated with [terraform-docs](https://terraform-docs.io); regenerate with `terraform-docs .` from the repository root.

<!-- BEGIN_TF_DOCS -->
### Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.5.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | ~> 3.100.0 |

### Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | ~> 3.100.0 |

### Resources

| Name | Type |
| ---- | ---- |
| [azurerm_network_security_group.zero_trust](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/network_security_group) | resource |
| [azurerm_private_dns_zone.enterprise_zones](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone) | resource |
| [azurerm_private_dns_zone_virtual_network_link.hub_links](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone_virtual_network_link) | resource |
| [azurerm_private_dns_zone_virtual_network_link.spoke_links](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone_virtual_network_link) | resource |
| [azurerm_resource_group.rg](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group) | resource |
| [azurerm_subnet.spoke1_default](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet) | resource |
| [azurerm_subnet.spoke2_default](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet) | resource |
| [azurerm_subnet_network_security_group_association.spoke1_nsg_bind](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet_network_security_group_association) | resource |
| [azurerm_subnet_network_security_group_association.spoke2_nsg_bind](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet_network_security_group_association) | resource |
| [azurerm_virtual_network.hub](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network) | resource |
| [azurerm_virtual_network.spoke1](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network) | resource |
| [azurerm_virtual_network.spoke2](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network) | resource |
| [azurerm_virtual_network_peering.hub_to_spoke1](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network_peering) | resource |
| [azurerm_virtual_network_peering.hub_to_spoke2](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network_peering) | resource |
| [azurerm_virtual_network_peering.spoke1_to_hub](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network_peering) | resource |
| [azurerm_virtual_network_peering.spoke2_to_hub](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network_peering) | resource |

### Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_environment"></a> [environment](#input\_environment) | The environment name (e.g., dev, test, prod). | `string` | n/a | yes |
| <a name="input_hub_vnet_cidr"></a> [hub\_vnet\_cidr](#input\_hub\_vnet\_cidr) | CIDR block for the Hub VNet | `list(string)` | <pre>[<br/>  "10.0.0.0/16"<br/>]</pre> | no |
| <a name="input_location"></a> [location](#input\_location) | Azure Region for the deployment | `string` | `"westeurope"` | no |
| <a name="input_private_dns_zones"></a> [private\_dns\_zones](#input\_private\_dns\_zones) | List of Private DNS Zones to create in the Hub | `list(string)` | <pre>[<br/>  "privatelink.blob.core.windows.net",<br/>  "privatelink.database.windows.net",<br/>  "privatelink.vaultcore.azure.net",<br/>  "privatelink.azurecr.io"<br/>]</pre> | no |
| <a name="input_rg_name"></a> [rg\_name](#input\_rg\_name) | Name of the Resource Group | `string` | `"rg-network-hub-spoke-base"` | no |
| <a name="input_spoke1_subnet_cidr"></a> [spoke1\_subnet\_cidr](#input\_spoke1\_subnet\_cidr) | Address prefixes for the default subnet in Spoke 1 | `list(string)` | <pre>[<br/>  "10.1.1.0/24"<br/>]</pre> | no |
| <a name="input_spoke1_vnet_cidr"></a> [spoke1\_vnet\_cidr](#input\_spoke1\_vnet\_cidr) | CIDR block for Spoke 1 VNet | `list(string)` | <pre>[<br/>  "10.1.0.0/16"<br/>]</pre> | no |
| <a name="input_spoke2_subnet_cidr"></a> [spoke2\_subnet\_cidr](#input\_spoke2\_subnet\_cidr) | Address prefixes for the default subnet in Spoke 2 | `list(string)` | <pre>[<br/>  "10.2.1.0/24"<br/>]</pre> | no |
| <a name="input_spoke2_vnet_cidr"></a> [spoke2\_vnet\_cidr](#input\_spoke2\_vnet\_cidr) | CIDR block for Spoke 2 VNet | `list(string)` | <pre>[<br/>  "10.2.0.0/16"<br/>]</pre> | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Standard tags to apply to all resources. | `map(string)` | `{}` | no |

### Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_hub_vnet_id"></a> [hub\_vnet\_id](#output\_hub\_vnet\_id) | The ID of the Hub Virtual Network |
| <a name="output_spoke1_vnet_id"></a> [spoke1\_vnet\_id](#output\_spoke1\_vnet\_id) | The ID of the Spoke 1 Virtual Network |
| <a name="output_spoke2_vnet_id"></a> [spoke2\_vnet\_id](#output\_spoke2\_vnet\_id) | The ID of the Spoke 2 Virtual Network |
<!-- END_TF_DOCS -->

---

## License

MIT. Free to use, modify, and distribute.

*Built by [David Woitzik](https://woitzik.dev) · [LinkedIn](https://linkedin.com/in/david-woitzik)*
