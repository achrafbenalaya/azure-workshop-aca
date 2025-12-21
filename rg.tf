# =================================================
# Resource Group
# =================================================
resource "azurerm_resource_group" "rg" {
  name     = "rg-internal-aca-demo"
  location = "westeurope"
}