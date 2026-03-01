---
applyTo: "**/aca.tf,**/acr.tf,**/managed-identity.tf"
---

# Container Resources Instructions

When generating or editing container-related files in this project:

## Azure Container Registry (acr.tf)

- SKU: **Standard minimum** — Basic has no Private Endpoint support; Premium only if geo-replication is needed
- `admin_enabled = false` — mandatory, no exceptions. Admin credentials are static and non-rotatable
- Name pattern: `acr${random_string.suffix.result}` (5–50 chars, alphanumeric only)
- Future ACR private endpoint: requires Standard+ SKU and a dedicated subnet

## Container App Environment

- Always reference the existing environment: `azurerm_container_app_environment.env`
- Workload profile: `"Consumption"` unless dedicated compute is explicitly required
- The CAE is internal (`internal_load_balancer_enabled = true`) — never change this

## Backend Container Apps — Zero Trust rules

```hcl
ingress {
  external_enabled = false   # MANDATORY for all backend services
  target_port      = 80
  transport        = "auto"
  traffic_weight {
    latest_revision = true
    percentage      = 100
  }
}
```

Internal FQDN pattern: `<app-name>.internal.<cae-default-domain>`
Use `http://` for inter-app calls within the same CAE — TLS is not terminated on internal FQDNs by default.

## Frontend Container Apps

- `external_enabled = true` — only for the public-facing frontend
- Inject backend URL via `env` block:

```hcl
env {
  name  = "BACKEND_API_URL"
  value = "http://${azurerm_container_app.backend.ingress[0].fqdn}"
}
```

## Managed Identity (Part 3 pattern)

Every Container App that pulls from ACR must have:

```hcl
identity {
  type = "SystemAssigned"
}

registry {
  server   = azurerm_container_registry.acr.login_server
  identity = "System"
}
```

Role assignments go in `managed-identity.tf` — not inline in `aca.tf`.

## Image references

- Placeholder (during development): `mcr.microsoft.com/azuredocs/containerapps-helloworld:latest`
- Production: `"${azurerm_container_registry.acr.login_server}/<service>:latest"`
- Never hardcode full image paths including registry hostname

## Resource sizing defaults

```hcl
cpu    = 0.25
memory = "0.5Gi"
min_replicas = 1   # Always-on; use 0 only for event-driven scale-to-zero
max_replicas = 3
```
