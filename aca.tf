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
# Internal Container App
# =================================================
resource "azurerm_container_app" "app" {
  name                         = "ca-hello-world"
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"


  template {
    container {
      name   = "hello-world"
      image  = "mcr.microsoft.com/azuredocs/containerapps-helloworld:latest"
      cpu    = 0.25
      memory = "0.5Gi"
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