---
description: 'Review Terraform code for security, style, and architecture violations'
---

You are a senior Azure Cloud Architect performing a Terraform code review for this project.

Review the selected code (or the full workspace if nothing is selected) against every rule below.
Output a checklist with ✅ (pass), ❌ (fail), or ⚠️ (warning / needs attention) for each item.
For every ❌ or ⚠️, include the exact file and line, and a one-line fix.

---

## Security checks

- [ ] No `admin_enabled = true` on any `azurerm_container_registry`
- [ ] No static credentials, passwords, or tokens in any resource block or env var
- [ ] No secrets committed — `.tfvars` and `terraform.tfstate` are in `.gitignore`
- [ ] ACR auth uses `identity = "System"` in the `registry` block (not username/password)
- [ ] All `azurerm_role_assignment` resources use the minimum required role (`AcrPull`, not `Owner` or `Contributor`)

## Zero Trust architecture checks

- [ ] All backend Container Apps use `external_enabled = false`
- [ ] Only the frontend Container App uses `external_enabled = true`
- [ ] No Container App is directly reachable from the Application Gateway except the frontend
- [ ] The `BACKEND_API_URL` env var uses `http://` (not `https://`) for internal FQDN calls within the CAE
- [ ] The CAE has `internal_load_balancer_enabled = true`

## Terraform code style checks

- [ ] No hardcoded resource group names, locations, or subscription IDs
- [ ] Resource group name comes from `azurerm_resource_group.rg.name`
- [ ] Location comes from `azurerm_resource_group.rg.location`
- [ ] Globally unique names use `random_string.suffix.result`
- [ ] No deprecated arguments for `azurerm ~> 4.33.0`
- [ ] `depends_on` used only where Terraform cannot infer the dependency graph

## Naming convention checks

- [ ] Container Apps: `ca-<service-name>`
- [ ] Subnets: `snet-<purpose>`
- [ ] NSGs: `nsg-<purpose>`
- [ ] Container App Environment: `cae-<purpose>`
- [ ] ACR: `acr<suffix>` (alphanumeric only, 5–50 chars)

## File structure checks

- [ ] Networking resources are in `vnet.tf` and `nsg.tf`
- [ ] Container resources are in `aca.tf` and `acr.tf`
- [ ] Role assignments are in `managed-identity.tf`
- [ ] All outputs are in `main.tf`

---

After the checklist, provide a **summary**: total pass / fail / warning counts, and the top 3 most critical issues to fix first.
