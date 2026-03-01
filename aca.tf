# =================================================
# Container App Environment (Internal)
# =================================================
resource "azurerm_container_app_environment" "env" {
  name                               = "cae-internal-demo"
  location                           = azurerm_resource_group.rg.location
  resource_group_name                = azurerm_resource_group.rg.name
  log_analytics_workspace_id         = azurerm_log_analytics_workspace.law.id
  infrastructure_subnet_id           = azurerm_subnet.aca_subnet.id
  internal_load_balancer_enabled     = true
  zone_redundancy_enabled            = false
  infrastructure_resource_group_name = "ME_cae-internal-demo_rg-internal-aca-demo_westeurope"

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  depends_on = [
    azurerm_subnet_network_security_group_association.aca_nsg_assoc
  ]
}

# =================================================
# Backend Container App (Internal only)
# =================================================
# external_enabled = false is the Zero Trust boundary here.
# The backend has NO ingress from outside the Container App Environment —
# not from the VNet, not from the Application Gateway, not from the internet.
# Only sibling apps inside the same CAE can resolve and reach its internal FQDN.
# This FQDN follows the pattern:
#   <app-name>.internal.<cae-default-domain>
resource "azurerm_container_app" "backend" {
  name                         = "ca-backend-api"
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  # Part 3: System-assigned Managed Identity for credential-free ACR pulls
  identity {
    type = "SystemAssigned"
  }

  # Part 3: Pull images from ACR using Managed Identity (no admin credentials)
  registry {
    server   = azurerm_container_registry.acr.login_server
    identity = "System"
  }

  template {
    container {
      name   = "backend-api"
      # Placeholder image — replace with ACR image reference in Part 3
      # e.g. "${azurerm_container_registry.acr.login_server}/backend:latest"
      image  = "mcr.microsoft.com/azuredocs/containerapps-helloworld:latest"
      cpu    = 0.25
      memory = "0.5Gi"
    }
    min_replicas = 1
    max_replicas = 3
  }

  ingress {
    external_enabled = false
    target_port      = 80
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
}

# =================================================
# Frontend Container App (Public via App Gateway)
# =================================================
# BACKEND_API_URL is injected as an env var so the frontend
# never hardcodes the backend address. The internal FQDN is only
# resolvable from within the CAE — traffic never leaves the environment.
resource "azurerm_container_app" "app" {
  name                         = "ca-hello-world"
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  # Part 3: System-assigned Managed Identity for credential-free ACR pulls
  identity {
    type = "SystemAssigned"
  }

  # Part 3: Pull images from ACR using Managed Identity (no admin credentials)
  registry {
    server   = azurerm_container_registry.acr.login_server
    identity = "System"
  }

  template {
    container {
      name   = "hello-world"
      image  = "mcr.microsoft.com/azuredocs/containerapps-helloworld:latest"
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name  = "BACKEND_API_URL"
        value = "http://${azurerm_container_app.backend.ingress[0].fqdn}"
      }
    }
    min_replicas = 1
    max_replicas = 3
  }

  ingress {
    external_enabled = true
    target_port      = 80
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
}
