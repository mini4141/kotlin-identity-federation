#!/usr/bin/env bash
# Exits non-zero if anything billable from this project is left. Direct calls are authoritative; the tag query can lag.
. "$(dirname "$0")/lib.sh"
. scripts/azure-env.sh
FAIL=0
check() { if [ -z "$2" ] || [ "$2" = 0 ] || [ "$2" = false ]; then echo "OK    $1"; else echo "FAIL  $1: $2"; FAIL=1; fi; }
echo "verify-destroyed @ $(date -u +%FT%TZ) (subscription redacted, region $LOCATION)"
check "resource group $RG exists" "$(az group exists --subscription "$SUB" -n "$RG")"
check "AKS clusters named aks-kif" "$(az aks list --subscription "$SUB" --query "length([?name=='aks-kif'])" -o tsv)"
check "PostgreSQL flexible servers pg-kif-*" "$(az postgres flexible-server list --subscription "$SUB" --query "length([?starts_with(name,'pg-kif-')])" -o tsv)"
check "container registries acrkif*" "$(az acr list --subscription "$SUB" --query "length([?starts_with(name,'acrkif')])" -o tsv)"
check "key vaults kv-kif-*" "$(az keyvault list --subscription "$SUB" --query "length([?starts_with(name,'kv-kif-')])" -o tsv)"
check "soft-deleted key vaults kv-kif-*" "$(az keyvault list-deleted --subscription "$SUB" --query "length([?starts_with(name,'kv-kif-')])" -o tsv)"
check "node resource group MC_${RG}_aks-kif_*" "$(az group list --subscription "$SUB" --query "length([?starts_with(name,'MC_${RG}_aks-kif')])" -o tsv)"
check "public IPs of the cluster LB" "$(az network public-ip list --subscription "$SUB" --query "length([?contains(resourceGroup,'aks-kif')])" -o tsv)"
check "managed disks of the cluster" "$(az disk list --subscription "$SUB" --query "length([?contains(resourceGroup,'aks-kif')])" -o tsv)"
check "Log Analytics workspaces law-kif-*" "$(az monitor log-analytics workspace list --subscription "$SUB" --query "length([?starts_with(name,'law-kif-')])" -o tsv)"
echo "--- tag query (Project=kotlin-identity-federation)"
T=$(az resource list --subscription "$SUB" --tag Project=kotlin-identity-federation --query "[].id" -o tsv | sed -E 's#/subscriptions/[^/]+#/subscriptions/<sub>#')
if [ -n "$T" ]; then echo "$T"; echo "NOTE  the tag index lags deletions; the direct checks above are authoritative"; else echo "OK    no tagged resources"; fi
[ $FAIL = 0 ] && echo "RESULT: nothing billable remains" || echo "RESULT: BILLABLE RESOURCES REMAIN"
exit $FAIL
