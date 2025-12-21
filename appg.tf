# =================================================
# Public IP for Application Gateway
# =================================================
resource "azurerm_public_ip" "appgw_pip" {
  name                = "pip-appgw"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

# =================================================
# Application Gateway (CHANGES MARKED)
# =================================================
resource "azurerm_application_gateway" "appgw" {
  name                = "appgw-aca-demo"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  sku {
    name     = "Standard_v2"
    tier     = "Standard_v2"
    capacity = 1
  }

  gateway_ip_configuration {
    name      = "appgw-ip-config"
    subnet_id = azurerm_subnet.appgw_subnet.id
  }

  frontend_port {
    name = "http-port"
    port = 80
  }

  frontend_ip_configuration {
    name                 = "appgw-frontend-ip"
    public_ip_address_id = azurerm_public_ip.appgw_pip.id
  }

  backend_address_pool {
    name = "aca-backend-pool"
    # Uses the internal FQDN of the Container App
    fqdns = [azurerm_container_app.app.ingress[0].fqdn]
  }

  # -----------------------------
  # CHANGED: Health probe
  # -----------------------------
  probe {
    name                = "aca-health-probe"
    protocol            = "Https"
    path                = "/"
    interval            = 30
    timeout             = 30
    unhealthy_threshold = 3

    pick_host_name_from_backend_http_settings = true

    match {
      status_code = ["200-399"]
    }
  }

  # -----------------------------
  # CHANGED: Backend HTTP settings
  # -----------------------------
  backend_http_settings {
    name                  = "aca-http-settings"
    cookie_based_affinity = "Disabled"
    port                  = 443
    protocol              = "Https"
    request_timeout       = 30

    host_name                           = azurerm_container_app.app.ingress[0].fqdn
    pick_host_name_from_backend_address = false

    probe_name = "aca-health-probe"
  }

  http_listener {
    name                           = "http-listener"
    frontend_ip_configuration_name = "appgw-frontend-ip"
    frontend_port_name             = "http-port"
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = "routing-rule"
    rule_type                  = "Basic"
    http_listener_name         = "http-listener"
    backend_address_pool_name  = "aca-backend-pool"
    backend_http_settings_name = "aca-http-settings"
    priority                   = 100
  }

  depends_on = [
    azurerm_container_app.app,
    azurerm_subnet_network_security_group_association.appgw_nsg_assoc,
    azurerm_private_dns_zone_virtual_network_link.aca_dns_link,
    azurerm_private_dns_a_record.aca_wildcard
  ]
}