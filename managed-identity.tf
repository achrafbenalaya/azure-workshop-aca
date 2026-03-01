# =================================================
# Managed Identity — AcrPull Role Assignments
# =================================================
# Prerequisite: Part 2 must be merged first.
# This file references azurerm_container_registry.acr (acr.tf from Part 2)
# and azurerm_container_app.backend (aca.tf from Part 2).
#
# Why role assignments in a separate file?
# Keeps identity/RBAC concerns isolated from compute definitions.
# Makes it trivial to audit "who can pull from ACR" without reading aca.tf.
#
# Why AcrPull and not Contributor?
# Least-privilege: AcrPull allows image pull only.
# Container Apps never need to push or manage the registry.
# =================================================

resource "azurerm_role_assignment" "frontend_acr_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app.app.identity[0].principal_id

  depends_on = [azurerm_container_app.app]
}

resource "azurerm_role_assignment" "backend_acr_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app.backend.identity[0].principal_id

  depends_on = [azurerm_container_app.backend]
}
