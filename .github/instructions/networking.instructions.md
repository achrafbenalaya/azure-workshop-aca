---
applyTo: "**/vnet.tf,**/nsg.tf,**/dns.tf"
---

# Networking File Instructions

When generating or editing networking files in this project:

## Subnets

- The ACA subnet (`snet-aca`) requires a **minimum /23 CIDR** — smaller ranges cause CAE provisioning failures
- Every subnet delegated to Container Apps **MUST** include:

```hcl
delegation {
  name = "aca-delegation"
  service_delegation {
    name    = "Microsoft.App/environments"
    actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
  }
}
```

- The Application Gateway subnet (`snet-appgw`) must NOT have a delegation block

## NSG Rules — Application Gateway Subnet

Always include these three inbound rules — Azure requires them for v2 SKU health:

| Rule name | Priority | Direction | Source | Port | Purpose |
|---|---|---|---|---|---|
| Allow-Internet-Inbound | 100 | Inbound | Internet | 80 / 443 | User traffic |
| Allow-GatewayManager | 110 | Inbound | GatewayManager | 65200-65535 | Azure health probes |
| Allow-AzureLoadBalancer | 120 | Inbound | AzureLoadBalancer | * | Platform requirement |

## NSG Rules — ACA Subnet

- Allow inbound from the AppGW subnet CIDR (`10.0.2.0/24`) only
- Allow outbound to Internet (Container Apps require outbound for image pulls and platform telemetry)
- Do NOT block intra-subnet traffic — Container Apps use it for east-west communication

## Private DNS

- Private DNS zone name comes from `azurerm_container_app_environment.env.default_domain` — never hardcode it
- Use `registration_enabled = false` on the VNet link — ACA manages its own DNS records
- The wildcard A record (`*`) must point to `azurerm_container_app_environment.env.static_ip_address`
