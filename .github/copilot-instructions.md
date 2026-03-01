# GitHub Copilot — Project Instructions

## Project Context

This is a 3-part Azure Container Apps infrastructure project using Terraform.
The architecture follows **Zero Trust principles** with internal-only networking.

- **Part 1 (main):** VNet, NSGs, Application Gateway, single frontend Container App
- **Part 2 (feature/part-2-microservices):** ACR, internal backend Container App, frontend-backend wiring
- **Part 3 (feature/part-3-automation):** Managed Identities, CI/CD, GitHub Copilot integration

Provider: `azurerm ~> 4.33.0` | Terraform: `>= 1.8.0` | Region: `westeurope`

---

## Architecture Rules — ALWAYS enforce these

- The Container App Environment uses an internal load balancer (`internal_load_balancer_enabled = true`)
- **Backend Container Apps MUST** use `external_enabled = false` — no exceptions
- **Only the frontend** Container App may use `external_enabled = true`
- All public traffic enters through the Application Gateway — NEVER directly to a Container App
- The ACR **MUST** have `admin_enabled = false` — use Managed Identity + `AcrPull` role instead
- Container images reference `azurerm_container_registry.acr.login_server` — never hardcode registry URLs
- Secrets belong in Azure Key Vault — never in Terraform variables, env vars, or source code

---

## Terraform Code Style

- Use resource references everywhere — `azurerm_resource_group.rg.name`, `azurerm_resource_group.rg.location`
- Use `random_string.suffix.result` as suffix for globally unique resource names (ACR, Log Analytics)
- No hardcoded strings for names, locations, or resource group names
- Use `depends_on` only when Terraform cannot infer the dependency graph automatically
- Avoid deprecated arguments — always check the latest `azurerm` provider docs before suggesting attributes
- Keep one resource concern per `.tf` file — networking in `vnet.tf`, containers in `aca.tf`, etc.
- All new outputs go in `main.tf` under the `# Outputs` section

---

## Naming Conventions

| Resource | Pattern | Example |
|---|---|---|
| Resource Group | `rg-<purpose>` | `rg-internal-aca-demo` |
| Virtual Network | `vnet-<purpose>` | `vnet-aca-demo` |
| Subnet | `snet-<purpose>` | `snet-aca`, `snet-appgw` |
| NSG | `nsg-<purpose>` | `nsg-aca`, `nsg-appgw` |
| Container App | `ca-<service>` | `ca-backend-api`, `ca-hello-world` |
| Container App Env | `cae-<purpose>` | `cae-internal-demo` |
| Log Analytics | `law-<purpose>-<suffix>` | `law-aca-demo-ab3k2m` |
| ACR | `acr<suffix>` | `acrab3k2m` |

---

## Security Requirements

- No static credentials anywhere in the codebase or pipelines
- ACR access via Managed Identity only (`AcrPull` role assignment)
- GitHub Actions authenticates to Azure via OIDC federation — no service principal secrets
- NSG rules: least-privilege — only the specific ports and CIDRs required
- Every backend Container App must have `external_enabled = false` — enforce in code review

---

## What NOT to do

- Do NOT suggest `admin_enabled = true` on any Container Registry
- Do NOT suggest `external_enabled = true` on backend Container Apps
- Do NOT hardcode subscription IDs, tenant IDs, or resource group names
- Do NOT add `terraform.tfstate` or `*.tfvars` to git — they are in `.gitignore`
- Do NOT use the `azurerm_container_app` deprecated `secret` block for registry auth — use `identity` instead
