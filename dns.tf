# =================================================
# Private DNS Zone Configuration (unchanged logic)
# =================================================
resource "azurerm_private_dns_zone" "aca_dns" {
  name                = azurerm_container_app_environment.env.default_domain
  resource_group_name = azurerm_resource_group.rg.name

  depends_on = [
    azurerm_container_app_environment.env
  ]
}

resource "azurerm_private_dns_zone_virtual_network_link" "aca_dns_link" {
  name                  = "aca-dns-link"
  resource_group_name   = azurerm_resource_group.rg.name
  private_dns_zone_name = azurerm_private_dns_zone.aca_dns.name
  virtual_network_id    = azurerm_virtual_network.vnet.id
  registration_enabled  = false
}

resource "azurerm_private_dns_a_record" "aca_wildcard" {
  name                = "*"
  zone_name           = azurerm_private_dns_zone.aca_dns.name
  resource_group_name = azurerm_resource_group.rg.name
  ttl                 = 300
  records             = [azurerm_container_app_environment.env.static_ip_address]
}