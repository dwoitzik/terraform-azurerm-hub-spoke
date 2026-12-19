# Azure Hub & Spoke Network Architecture

[![Terraform Registry](https://img.shields.io/badge/registry-dwoitzik%2Fhub--spoke-844FBA?logo=terraform)](https://registry.terraform.io/modules/dwoitzik/hub-spoke/azurerm/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.txt)
[![CI](https://github.com/dwoitzik/terraform-azurerm-hub-spoke/actions/workflows/tf-linter.yml/badge.svg)](https://github.com/dwoitzik/terraform-azurerm-hub-spoke/actions/workflows/tf-linter.yml)

> **Status: pre-1.0.** CI runs `terraform fmt`, `validate`, `tflint` and Checkov on every push, but this has never been through `terraform plan`/`apply` against a real Azure subscription. That proves syntax, not that it works. Reaching 1.0 needs a real plan-and-apply pass, which needs the operator (an Azure subscription, credentials, and someone watching the apply).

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
- **Spoke NSG**: One NSG bound to the default subnet of both spokes. By default it admits all traffic from the `VirtualNetwork` service tag; an allow-list mode is opt-in (see [NSG behaviour](#nsg-behaviour))
- **NSG logging (opt-in)**: Set `log_analytics_workspace_id` to send the NSG resource logs to a workspace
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
  version = "~> 0.3"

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

## NSG behaviour

The NSG is named `nsg-zero-trust-<environment>`. With the default inputs that name promises more than the rules deliver, and earlier versions of this README called it "pre-hardened" and "audit-ready". It is neither:

- `Allow-VNet-Inbound` at priority 100 allows every protocol and port from `VirtualNetwork` to `VirtualNetwork`. The service tag covers the VNet itself, peered VNets (the hub) and connected on-premises ranges. 100 is the first priority Azure allows, so no rule can be placed in front of it.
- `Deny-Internet-Inbound` at priority 4096 changes nothing, because Azure's default rule `DenyAllInbound` (65500) drops the same traffic. It only makes the intent visible.
- There are no outbound rules. Azure's defaults allow outbound traffic to the VNet and to the internet.

The two spokes are still isolated from each other, because they are not peered with each other and VNet peering is not transitive. That isolation comes from the topology, not from the NSG.

To turn the NSG into an allow-list inside a spoke:

```hcl
module "hub_spoke" {
  # ...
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
}
```

With `allow_vnet_inbound = false` the module drops the rule at priority 100 and adds `Allow-AzureLoadBalancer-Inbound` (4094) and `Deny-VNet-Inbound` (4095). The deny rule is needed because Azure's default rule 65000 would otherwise still admit all VNet traffic. The load balancer rule is needed because the `VirtualNetwork` tag includes the host address that health probes come from. The default stays `true` so that upgrading does not cut existing traffic; the Azure resource name stays as it is so that the NSG is not replaced.

Sources: [Network security groups](https://learn.microsoft.com/azure/virtual-network/network-security-groups-overview), [Virtual network service tags](https://learn.microsoft.com/azure/virtual-network/service-tags-overview).

## Logging

By default the module creates no diagnostic setting. With `log_analytics_workspace_id` set, it sends the NSG resource logs `NetworkSecurityGroupEvent` and `NetworkSecurityGroupRuleCounter` to that workspace. These logs say which rules were applied to virtual machines and how often. They are not flow logs: they do not record individual connections. NSG flow logs can no longer be created and retire on 2027-09-30; their successor, virtual network flow logs, needs a Network Watcher and a storage account and is not part of this module ([Flow logging for network security groups](https://learn.microsoft.com/azure/network-watcher/nsg-flow-logs-overview)).

## Upgrading from 0.2.x

0.3.0 adds the inputs `allow_vnet_inbound`, `inbound_allow_rules` and `log_analytics_workspace_id` and the output `nsg_id`. All defaults reproduce 0.2.x, so an existing deployment plans with no changes.

## Upgrading from 0.1.x

0.1.x kept the module code in a `terraform/` subdirectory and shipped its own `provider "azurerm"` block. Both changed:

- **Source path**: the module now lives at the repository root. Replace `source = "github.com/dwoitzik/terraform-azurerm-hub-spoke//terraform?ref=v0.1.0"` with the registry source above (or `github.com/dwoitzik/terraform-azurerm-hub-spoke?ref=<tag>` without the `//terraform` suffix).
- **Provider configuration**: the module no longer contains a `provider "azurerm"` block. Configure `provider "azurerm" { features {} }` in the calling root module. This also makes `count`, `for_each` and `depends_on` usable on the module block.

Resource addresses inside the module are unchanged, so no `moved` blocks or state surgery are needed.

## Repository Structure

```
.
├── main.tf                  # Resource group, VNets & peerings
├── nsg.tf                   # Spoke NSG, spoke subnets, opt-in NSG logging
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
- The NSG does not segment anything inside a spoke unless `allow_vnet_inbound = false` is set, and it has no outbound rules (see [NSG behaviour](#nsg-behaviour))
- No flow logs
- The two spokes are written out as individual resources; a third spoke means changing the module
- The provider constraint is `azurerm ~> 3.100.0`. A migration to azurerm 4 is open
- `use_remote_gateways` is not set, so VPN/ExpressRoute traffic will not route through a Hub Gateway by default

---

## Write-up

Read the full technical breakdown (NSGs, DINE-policy bypass logic, centralized Private DNS):

**[Hub & Spoke with Zero-Trust NSGs and Private DNS →](https://woitzik.dev/blog/azure-terraform-hub-spoke-zero-trust/)**

Regulated environments (ISO 27001, NIS2, KRITIS) tend to hit the same three walls: centralized Private DNS zones fighting Azure Policy's `DeployIfNotExists` remediation, DINE-policy state drift, and subnet-level NSGs. The module covers the first two and gives a starting point for the third. It has not been through an audit.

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
| [azurerm_monitor_diagnostic_setting.nsg](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_diagnostic_setting) | resource |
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
| <a name="input_allow_vnet_inbound"></a> [allow\_vnet\_inbound](#input\_allow\_vnet\_inbound) | Keep the Allow-VNet-Inbound rule at priority 100 (0.2.x behaviour): every source covered by the VirtualNetwork service tag reaches the spoke subnets on every port. Set to false to replace it with an explicit load balancer probe allow and a Deny-VNet-Inbound rule, so that only the flows in inbound\_allow\_rules are admitted. | `bool` | `true` | no |
| <a name="input_hub_vnet_cidr"></a> [hub\_vnet\_cidr](#input\_hub\_vnet\_cidr) | CIDR block for the Hub VNet | `list(string)` | <pre>[<br/>  "10.0.0.0/16"<br/>]</pre> | no |
| <a name="input_inbound_allow_rules"></a> [inbound\_allow\_rules](#input\_inbound\_allow\_rules) | Inbound allow rules for the spoke NSG. Priorities 101 to 4093 are free; 100 and 4094 to 4096 are used by the module. Only useful together with allow\_vnet\_inbound = false, otherwise the rule at priority 100 already admits all VNet traffic. | <pre>list(object({<br/>    name                       = string<br/>    priority                   = number<br/>    protocol                   = string<br/>    source_address_prefix      = string<br/>    destination_port_range     = string<br/>    destination_address_prefix = optional(string, "*")<br/>  }))</pre> | `[]` | no |
| <a name="input_location"></a> [location](#input\_location) | Azure Region for the deployment | `string` | `"westeurope"` | no |
| <a name="input_log_analytics_workspace_id"></a> [log\_analytics\_workspace\_id](#input\_log\_analytics\_workspace\_id) | Resource ID of a Log Analytics workspace. When set, the module sends the NSG resource logs (NetworkSecurityGroupEvent, NetworkSecurityGroupRuleCounter) to it. Default null: no diagnostic setting. | `string` | `null` | no |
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
| <a name="output_nsg_id"></a> [nsg\_id](#output\_nsg\_id) | The ID of the Network Security Group bound to the spoke subnets |
| <a name="output_spoke1_vnet_id"></a> [spoke1\_vnet\_id](#output\_spoke1\_vnet\_id) | The ID of the Spoke 1 Virtual Network |
| <a name="output_spoke2_vnet_id"></a> [spoke2\_vnet\_id](#output\_spoke2\_vnet\_id) | The ID of the Spoke 2 Virtual Network |
<!-- END_TF_DOCS -->

---

## License

MIT. Free to use, modify, and distribute.

*Built by [David Woitzik](https://woitzik.dev) · [LinkedIn](https://linkedin.com/in/david-woitzik)*
