# =================================================
# Azure Container Registry
# =================================================
# Standard SKU: enables geo-replication readiness, content trust,
# and is the minimum tier that supports Private Endpoints (Part 3).
# admin_enabled = false enforces RBAC-only access. In Part 3 we will
# grant the ACA Managed Identity the AcrPull built-in role instead of
# using admin credentials, which would be a static secret anti-pattern.
resource "azurerm_container_registry" "acr" {
  name                = "acr${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "Standard"
  admin_enabled       = false
}
