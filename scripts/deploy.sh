#!/usr/bin/env bash
# Phase 2: Terraform (AKS, ACR, PostgreSQL Flexible Server, Key Vault, Log Analytics), images to ACR,
# Helm with Key Vault CSI secrets and public LoadBalancers, OpenAM configuration and demo data.
. "$(dirname "$0")/lib.sh"
. scripts/k8s-common.sh
. scripts/azure-env.sh
export MODE=k8s
log "subscription: $(az account show --query '{name:name,state:state}' -o tsv)"
grep -q "^Cloud window:" PROGRESS.md || sed -i "0,/^## Requirement coverage/s//Cloud window: started $(date -u +%FT%TZ) (first terraform apply)\n\n## Requirement coverage/" PROGRESS.md
tf init -input=false >/dev/null
tf apply -input=false -auto-approve
ACR=$(tf output -raw acr_login_server); ACR_NAME=$(tf output -raw acr_name)
KV=$(tf output -raw key_vault_name); TENANT=$(tf output -raw tenant_id); KVID=$(tf output -raw kv_identity_client_id)
PG=$(tf output -raw pg_fqdn)
az aks get-credentials --subscription "$SUB" -g "$RG" -n "$(tf output -raw aks_name)" --file "$(cygpath -m "$KUBECONFIG" 2>/dev/null || echo "$KUBECONFIG")" --overwrite-existing >/dev/null
az acr login --subscription "$SUB" -n "$ACR_NAME" >/dev/null
TAG=$(git rev-parse --short HEAD)
for i in hub sample-app openidm scimsync; do docker tag "kif/$i:dev" "$ACR/$i:$TAG"; docker push -q "$ACR/$i:$TAG"; done
chart_files
helm upgrade --install idhub charts/idhub -n kif --create-namespace --wait=false \
  --set image.registry="$ACR" --set image.tag="$TAG" --set publicServices=true --set openamClusterIP=10.0.100.100 \
  --set secrets.mode=keyvault --set secrets.keyVault.name="$KV" --set secrets.keyVault.tenantId="$TENANT" \
  --set secrets.keyVault.identityClientId="$KVID" \
  --set postgres.external=true --set postgres.host="$PG" --set postgres.sslmode=require
wait_rollout
ip() { kc get svc "$1" -o jsonpath='{.status.loadBalancer.ingress[0].ip}'; }
for _ in $(seq 1 60); do [ -n "$(ip hub-public)" ] && [ -n "$(ip sample-app-public)" ] && [ -n "$(ip openam-public)" ] && break; sleep 5; done
printf 'HUB_IP=%s\nAPP_IP=%s\nOPENAM_IP=%s\nPG_HOST=%s\nPG_SSLMODE=require\n' "$(ip hub-public)" "$(ip sample-app-public)" "$(ip openam-public)" "$PG" > .local/cloud.env
set -a; . .local/cloud.env; set +a
k8s_configure
log "deployed: hub $HUB_IP:9000, app $APP_IP:8081, openam $OPENAM_IP:8080 (names *.example.test, see .local/cloud.env)"
