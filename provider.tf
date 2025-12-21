terraform {
  required_version = ">= 1.8.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.33.0"
    }
  }
}
provider "azurerm" {
  subscription_id = "522dce82-4ede-41d5-9e97-9e73059011bb"
  features {
  }
}