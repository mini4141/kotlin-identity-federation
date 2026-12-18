terraform {
  required_version = ">= 1.9"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.40" }
    random  = { source = "hashicorp/random", version = "~> 3.7" }
  }
}

provider "azurerm" {
  subscription_id = var.subscription_id
  features {
    key_vault { purge_soft_delete_on_destroy = true }
    resource_group { prevent_deletion_if_contains_resources = false }
  }
}

variable "subscription_id" { type = string }
variable "location" {
  type    = string
  default = "southeastasia"
}

data "azurerm_client_config" "me" {}

locals {
  name = "kotlin-identity-federation"
  tags = { Project = local.name, Ephemeral = "true", ManagedBy = "terraform", Owner = "alvieirvansyah" }
  # Same secrets as the local stack: .local/.env and .local/keys (gitignored), copied into Key Vault
  env = { for l in compact(split("\n", replace(file("${path.module}/../.local/.env"), "\r", ""))) :
  split("=", l)[0] => join("=", slice(split("=", l), 1, length(split("=", l)))) if length(regexall("^[A-Z_]+=", l)) > 0 }
  signing_keys = { for f in fileset("${path.module}/../.local/keys", "signing-key-*.pem") :
  trimsuffix(f, ".pem") => file("${path.module}/../.local/keys/${f}") }
}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${local.name}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-kif"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  address_space       = ["10.10.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "aks" {
  name                 = "snet-aks"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.10.0.0/20"]
}

resource "azurerm_subnet" "pg" {
  name                 = "snet-pg"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.10.16.0/24"]
  delegation {
    name = "pg"
    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_log_analytics_workspace" "law" {
  name                = "law-kif-${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 30 # the minimum for PerGB2018; the workspace is deleted with the group
  daily_quota_gb      = 1
  tags                = local.tags
}

resource "azurerm_container_registry" "acr" {
  name                = "acrkif${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = local.tags
}

resource "azurerm_kubernetes_cluster" "aks" {
  name                = "aks-kif"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  dns_prefix          = "kif-${random_string.suffix.result}"
  sku_tier            = "Free"
  tags                = local.tags

  default_node_pool {
    name            = "system"
    vm_size         = "Standard_FX2ms_v2"
    node_count      = 2
    os_disk_size_gb = 64
    vnet_subnet_id  = azurerm_subnet.aks.id
    tags            = local.tags
    upgrade_settings { max_surge = "10%" }
  }

  identity { type = "SystemAssigned" }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    pod_cidr            = "10.244.0.0/16"
    service_cidr        = "10.0.0.0/16"
    dns_service_ip      = "10.0.0.10"
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"
  }

  oms_agent {
    log_analytics_workspace_id      = azurerm_log_analytics_workspace.law.id
    msi_auth_for_monitoring_enabled = true
  }

  key_vault_secrets_provider { secret_rotation_enabled = false }
}

resource "azurerm_role_assignment" "acr_pull" {
  scope                            = azurerm_container_registry.acr.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.aks.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}

resource "azurerm_key_vault" "kv" {
  name                       = "kv-kif-${random_string.suffix.result}"
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = var.location
  tenant_id                  = data.azurerm_client_config.me.tenant_id
  sku_name                   = "standard"
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = local.tags

  access_policy { # the deployer writes the secrets
    tenant_id          = data.azurerm_client_config.me.tenant_id
    object_id          = data.azurerm_client_config.me.object_id
    secret_permissions = ["Get", "List", "Set", "Delete", "Purge", "Recover"]
  }
  access_policy { # the AKS Key Vault CSI driver reads them
    tenant_id          = data.azurerm_client_config.me.tenant_id
    object_id          = azurerm_kubernetes_cluster.aks.key_vault_secrets_provider[0].secret_identity[0].object_id
    secret_permissions = ["Get"]
  }
}

resource "azurerm_key_vault_secret" "env" {
  for_each     = nonsensitive(toset(keys(local.env)))
  name         = lower(replace(each.key, "_", "-"))
  value        = local.env[each.key]
  key_vault_id = azurerm_key_vault.kv.id
  tags         = local.tags
}

resource "azurerm_key_vault_secret" "signing" {
  for_each     = local.signing_keys
  name         = each.key
  value        = each.value
  content_type = "application/x-pem-file"
  key_vault_id = azurerm_key_vault.kv.id
  tags         = local.tags
}

resource "azurerm_private_dns_zone" "pg" {
  name                = "kif.private.postgres.database.azure.com"
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "pg" {
  name                  = "pg-link"
  resource_group_name   = azurerm_resource_group.rg.name
  private_dns_zone_name = azurerm_private_dns_zone.pg.name
  virtual_network_id    = azurerm_virtual_network.vnet.id
  tags                  = local.tags
}

resource "azurerm_postgresql_flexible_server" "pg" {
  name                          = "pg-kif-${random_string.suffix.result}"
  resource_group_name           = azurerm_resource_group.rg.name
  location                      = var.location
  version                       = "16"
  sku_name                      = "GP_Standard_D2ds_v4"
  storage_mb                    = 32768
  backup_retention_days         = 7
  geo_redundant_backup_enabled  = false
  public_network_access_enabled = false # private: only the VNet reaches it
  delegated_subnet_id           = azurerm_subnet.pg.id
  private_dns_zone_id           = azurerm_private_dns_zone.pg.id
  administrator_login           = "idhub"
  administrator_password        = local.env["PG_PASSWORD"]
  tags                          = local.tags
  lifecycle { ignore_changes = [zone] }
  depends_on = [azurerm_private_dns_zone_virtual_network_link.pg]
}

resource "azurerm_postgresql_flexible_server_database" "idhub" {
  name      = "idhub"
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

output "resource_group" { value = azurerm_resource_group.rg.name }
output "aks_name" { value = azurerm_kubernetes_cluster.aks.name }
output "acr_login_server" { value = azurerm_container_registry.acr.login_server }
output "acr_name" { value = azurerm_container_registry.acr.name }
output "key_vault_name" { value = azurerm_key_vault.kv.name }
output "tenant_id" { value = data.azurerm_client_config.me.tenant_id }
output "kv_identity_client_id" { value = azurerm_kubernetes_cluster.aks.key_vault_secrets_provider[0].secret_identity[0].client_id }
output "pg_fqdn" { value = azurerm_postgresql_flexible_server.pg.fqdn }
output "law_name" { value = azurerm_log_analytics_workspace.law.name }

# Container Insights with managed-identity auth needs a data collection rule bound to the cluster
resource "azurerm_monitor_data_collection_rule" "ci" {
  name                = "dcr-kif-ci"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  tags                = local.tags

  destinations {
    log_analytics {
      name                  = "law"
      workspace_resource_id = azurerm_log_analytics_workspace.law.id
    }
  }
  data_flow {
    streams      = ["Microsoft-ContainerLogV2", "Microsoft-KubePodInventory", "Microsoft-KubeEvents"]
    destinations = ["law"]
  }
  data_sources {
    extension {
      name           = "ContainerInsightsExtension"
      extension_name = "ContainerInsights"
      streams        = ["Microsoft-ContainerLogV2", "Microsoft-KubePodInventory", "Microsoft-KubeEvents"]
      extension_json = jsonencode({
        dataCollectionSettings = { interval = "1m", namespaceFilteringMode = "Include", namespaces = ["kif"], enableContainerLogV2 = true }
      })
    }
  }
}

resource "azurerm_monitor_data_collection_rule_association" "ci" {
  name                    = "ContainerInsightsExtension"
  target_resource_id      = azurerm_kubernetes_cluster.aks.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.ci.id
}
