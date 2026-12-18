#!/usr/bin/env bash
# Phase 3: idempotent teardown. Helm release and LoadBalancers first, ACR emptied, then terraform destroy,
# then a purge of the soft-deleted Key Vault. Safe to re-run.
. "$(dirname "$0")/lib.sh"
. scripts/azure-env.sh
if [ -f "$KUBECONFIG" ] && kubectl get ns kif >/dev/null 2>&1; then
  helm uninstall idhub -n kif --wait --timeout 5m || true
  kubectl delete svc -n kif --all --wait=true --timeout=180s || true
fi
ACR_NAME=$(tf output -raw acr_name 2>/dev/null || true)
KV=$(tf output -raw key_vault_name 2>/dev/null || true)
if [ -n "$ACR_NAME" ] && az acr show --subscription "$SUB" -n "$ACR_NAME" >/dev/null 2>&1; then
  for r in $(az acr repository list --subscription "$SUB" -n "$ACR_NAME" -o tsv); do
    az acr repository delete --subscription "$SUB" -n "$ACR_NAME" --repository "$r" --yes >/dev/null; done
fi
if [ -f infra/terraform.tfstate ]; then tf destroy -input=false -auto-approve; fi
if [ "$(az group exists --subscription "$SUB" -n "$RG")" = true ]; then
  az group delete --subscription "$SUB" -n "$RG" --yes; fi
for k in ${KV:-} $(az keyvault list-deleted --subscription "$SUB" --query "[?properties.tags.Project=='kotlin-identity-federation'].name" -o tsv 2>/dev/null); do
  az keyvault purge --subscription "$SUB" -n "$k" 2>/dev/null && log "purged Key Vault $k" || true
done
rm -f "$KUBECONFIG"
log "destroy finished $(date -u +%FT%TZ)"
