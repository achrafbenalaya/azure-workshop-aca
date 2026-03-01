
# =================================================
# Log Analytics Workspace
# =================================================
resource "azurerm_log_analytics_workspace" "law" {
  name                = "law-aca-demo-${random_string.suffix.result}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
}

# =================================================
# Random suffix for unique names
# =================================================
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

# =================================================
# Outputs
# =================================================
output "application_gateway_public_ip" {
  value       = azurerm_public_ip.appgw_pip.ip_address
  description = "Public IP address of Application Gateway"
}

output "container_app_fqdn" {
  value       = azurerm_container_app.app.ingress[0].fqdn
  description = "Internal FQDN of Container App"
}

output "container_app_url" {
  value       = "http://${azurerm_public_ip.appgw_pip.ip_address}"
  description = "Public URL to access the application via Application Gateway"
}

output "container_app_static_ip" {
  value       = azurerm_container_app_environment.env.static_ip_address
  description = "Static IP of the Container App Environment"
}

output "private_dns_zone_name" {
  value       = azurerm_private_dns_zone.aca_dns.name
  description = "Private DNS Zone name for Container Apps"
}

# =================================================
# Part 2 Outputs
# =================================================
output "acr_login_server" {
  value       = azurerm_container_registry.acr.login_server
  description = "ACR login server — used as image prefix in container definitions"
}

output "backend_app_fqdn" {
  value       = azurerm_container_app.backend.ingress[0].fqdn
  description = "Internal FQDN of the Backend Container App (resolvable only within the CAE)"
}
