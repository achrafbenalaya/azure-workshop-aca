---
description: 'Scaffold a new Azure Container App following project conventions'
---

You are helping scaffold a new `azurerm_container_app` resource for this project.

Before generating code, ask the user:
1. **Service name** — used as `ca-<name>` (e.g., "payment" → `ca-payment`)
2. **Role** — is this a **backend** (internal, API/worker) or **frontend** (external, user-facing)?
3. **Port** — what port does the container listen on? (default: 80)

Then generate the full resource block following these rules:

---

## For a BACKEND service

```hcl
resource "azurerm_container_app" "<name>" {
  name                         = "ca-<name>"
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  identity {
    type = "SystemAssigned"
  }

  registry {
    server   = azurerm_container_registry.acr.login_server
    identity = "System"
  }

  template {
    container {
      name   = "<name>"
      image  = "mcr.microsoft.com/azuredocs/containerapps-helloworld:latest"
      cpu    = 0.25
      memory = "0.5Gi"
    }
    min_replicas = 1
    max_replicas = 3
  }

  ingress {
    external_enabled = false   # Internal only — Zero Trust boundary
    target_port      = <port>
    transport        = "auto"
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
}
```

Also add to `managed-identity.tf`:
```hcl
resource "azurerm_role_assignment" "<name>_acr_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app.<name>.identity[0].principal_id
}
```

---

## For a FRONTEND service

Same as backend but:
- `external_enabled = true`
- Add env block pointing to backend:

```hcl
env {
  name  = "BACKEND_API_URL"
  value = "http://${azurerm_container_app.<backend_name>.ingress[0].fqdn}"
}
```

---

## Always add to main.tf

```hcl
output "<name>_app_fqdn" {
  value       = azurerm_container_app.<name>.ingress[0].fqdn
  description = "FQDN of the <name> Container App"
}
```

Remind the user: this branch requires Part 2 to be merged first (`acr.tf` must exist for the `registry` block to resolve).
