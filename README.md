# aca — Azure Container Apps Workshop (ACA + Application Gateway)

This repository provides Terraform code and lab material that deploys an internal Azure Container Apps environment fronted by an Application Gateway. It demonstrates secure internal networking patterns (private DNS, delegated ACA subnet, NSGs) and an Application Gateway terminating TLS/HTTP toward internal Container Apps.

Target audience: DevOps engineers, Platform engineers, and Cloud architects exploring Azure Container Apps networking patterns.

Azure services used (high level):
- Azure Resource Group
- Virtual Network and Subnets
- Network Security Groups
- Public IP (for Application Gateway)
- Application Gateway (v2)
- Azure Container Apps Environment + Container Apps
- Private DNS Zone (private resolution for Container Apps)
- Log Analytics Workspace

**Repository quick links**
- Terraform entry files: [main.tf](main.tf), [provider.tf](provider.tf)
- Network: [vnet.tf](vnet.tf), [nsg.tf](nsg.tf)
- App Gateway: [appg.tf](appg.tf)
- Container Apps: [aca.tf](aca.tf)
- Private DNS: [dns.tf](dns.tf)

## Architecture

Mermaid diagram (reflects Terraform resources and relationships):

```mermaid
flowchart TD
    Internet((Internet))
    User((User))

    subgraph Azure["Azure Subscription"]
      RG["Resource Group: rg-internal-aca-demo"]

      subgraph VNet["Virtual Network: vnet-aca-demo"]
        SubnetAppGW["Subnet: snet-appgw"]
        SubnetACA["Subnet: snet-aca (delegated)"]
      end

      PIP["Public IP: pip-appgw"]
      AppGW["Application Gateway: appgw-aca-demo"]
      CAE["Container Apps Environment: cae-internal-demo"]
      CA["Container App: ca-hello-world"]
      DNS["Private DNS Zone: aca default domain"]
      LAW["Log Analytics Workspace: law-aca-demo-suffix"]
    end

    User --> Internet
    Internet --> PIP
    PIP --> AppGW
    AppGW -->|Backend pool FQDN| CA
    AppGW --> SubnetAppGW
    CA --> CAE
    CAE --> SubnetACA
    SubnetACA --> VNet
    VNet --> RG
    CAE --> LAW
    DNS --> VNet
```

### Architecture notes
- Application Gateway exposes a public IP and routes traffic to the Container App using the Container App internal FQDN (private DNS + ILB-enabled Container Apps Environment).
- The Container Apps Environment is deployed into a delegated subnet (`snet-aca`) with an internal load balancer enabled. NSGs restrict traffic between subnets.

## Azure Resources Inventory

| Resource Type | Logical name | Description | Dependencies |
|---|---|---|---|
| azurerm_resource_group | `azurerm_resource_group.rg` | Resource group `rg-internal-aca-demo` | — |
| azurerm_virtual_network | `azurerm_virtual_network.vnet` | VNet `vnet-aca-demo` | `rg` |
| azurerm_subnet | `azurerm_subnet.aca_subnet` | Subnet delegated to Container Apps (snet-aca) | `vnet` |
| azurerm_subnet | `azurerm_subnet.appgw_subnet` | Subnet for Application Gateway (snet-appgw) | `vnet` |
| azurerm_network_security_group | `azurerm_network_security_group.appgw_nsg` | NSG on AppGW subnet with rules for GatewayManager/AzureLoadBalancer | `rg` |
| azurerm_network_security_group | `azurerm_network_security_group.aca_nsg` | NSG on ACA subnet (allows AppGW -> ACA) | `rg` |
| azurerm_subnet_network_security_group_association | `* _assoc` | Associates NSGs to subnets | `subnet`, `nsg` |
| azurerm_public_ip | `azurerm_public_ip.appgw_pip` | Public IP for Application Gateway | `rg` |
| azurerm_application_gateway | `azurerm_application_gateway.appgw` | Application Gateway v2 routing HTTP to Container App FQDN | `appgw_pip`, `subnet`, `container_app` |
| azurerm_log_analytics_workspace | `azurerm_log_analytics_workspace.law` | Log Analytics workspace for Container Apps/monitoring | `rg` |
| azurerm_container_app_environment | `azurerm_container_app_environment.env` | Container Apps environment (internal, ILB-enabled) | `subnet`, `law` |
| azurerm_container_app | `azurerm_container_app.app` | Container App `ca-hello-world` (internal) | `container_app_environment` |
| azurerm_private_dns_zone | `azurerm_private_dns_zone.aca_dns` | Private DNS zone using Container App domain | `container_app_environment` |
| azurerm_private_dns_zone_virtual_network_link | `azurerm_private_dns_zone_virtual_network_link.aca_dns_link` | Links private DNS to VNet | `vnet`, `private_dns_zone` |
| azurerm_private_dns_a_record | `azurerm_private_dns_a_record.aca_wildcard` | Wildcard A record pointing to CAE static IP | `container_app_environment`, `private_dns_zone` |
| random_string | `random_string.suffix` | Random suffix used in resource names | — |

> Only resources defined in the `.tf` files are listed above.

## Terraform inputs (variables)

This repository currently does not define `variables.tf`; many values are hardcoded (resource names, locations, provider subscription). Recommended next steps:
- Introduce `variables.tf` to parameterize `location`, `resource_group_name`, names, and `subscription_id`.
- Use `.tfvars` or environment variables for secrets and sensitive values.

## Terraform outputs

Outputs found in `main.tf`:

| Name | Description | Example / Notes |
|---|---|---|
| `application_gateway_public_ip` | Public IP address of Application Gateway | e.g., `52.174.12.34` |
| `container_app_fqdn` | Internal FQDN of Container App | e.g., `myapp.aca.eastus.azurecontainerapps.io` |
| `container_app_url` | Public URL using Application Gateway IP | `http://<application_gateway_public_ip>` |
| `container_app_static_ip` | Static IP of the Container App Environment (ILB) | Private IP in VNet |
| `private_dns_zone_name` | Private DNS Zone name created for ACA domain | e.g., `<aca-domain>` |

## Why this project is useful
- Demonstrates a practical pattern for exposing internal Container Apps via an Application Gateway while keeping the app environment internal.
- Shows subnet delegation for Container Apps, NSG rules for least-privilege communication, and private DNS integration for internal resolution.
- Useful as a workshop, PoC, or baseline for production hardening and modularization.

Design decisions and best practices applied:
- Delegated subnet for ACA to meet Azure requirements.
- ILB-enabled Container Apps Environment when internal-only app fronted by AppGW.
- NSGs scoped to subnet-level access rather than broad allow rules.
- Log Analytics workspace for monitoring and diagnostics.

## Getting started

Prerequisites
- Terraform >= 1.8.0 (repo specifies `required_version` in [provider.tf](provider.tf))
- Azure CLI (`az`) and an account with appropriate RBAC to create networking, compute, and monitoring resources
- Recommended: create a dedicated Service Principal for automation

Deploy

```bash
git clone <your-repo-url>
cd aca

# Initialize providers
terraform init

# Create an execution plan (outputs a local plan file)
terraform plan -out=tfplan

# Apply the previously created plan
terraform apply "tfplan"
```

Notes
- The repository contains `.gitignore` to exclude `.terraform/`, `*.tfstate*`, `*.tfvars`, and `*.tfplan` files — keep these local and out of source control.
- The provider `subscription_id` is currently hardcoded in `provider.tf`; replace it with a variable or use environment credentials for CI.

## Repository structure

```
.
├── aca.tf            # Container Apps environment + apps
├── appg.tf           # Application Gateway + Public IP
├── dns.tf            # Private DNS zone + records
├── nsg.tf            # NSGs and associations
├── vnet.tf           # VNet and subnets
├── rg.tf             # Resource Group
├── main.tf           # outputs and shared resources (Log Analytics, random)
├── provider.tf       # provider and required_version
├── .gitignore
└── README.md
```

## Security & Assumptions
- Secrets: no secrets should be stored in source. Use `az keyvault`, environment variables, or CI secret stores for credentials.
- State: remote state (Azure Storage account with lock + RBAC) is recommended for teams; this repo uses local state by default (`terraform.tfstate`).
- Networking: the design assumes internal-only Container Apps with Application Gateway as ingress. If exposing Container Apps directly, review NSGs and egress rules.

## Support & Contributions
- Open an issue to report bugs or request enhancements.
- Pull requests are welcome; keep changes small and document rationale.
- For contribution guidance see `CONTRIBUTING.md` (add one if you plan to accept external contributions).

Maintainer: Achraf Ben Alaya (achrafbenalaya)

## Suggested follow-ups (I can do these for you)
- Parameterize resource names and location with `variables.tf` and an example `terraform.tfvars`.
- Add `backend.tf` to configure remote state (Azure Storage + container).
- Add GitHub Actions that run `terraform fmt` and `terraform validate`.


