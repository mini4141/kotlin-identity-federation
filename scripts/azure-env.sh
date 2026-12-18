#!/usr/bin/env bash
# Azure context for deploy/destroy/verify: subscription from `az account show`, kubeconfig in .local/.
SUB=$(az account show --query id -o tsv 2>/dev/null) || true
if [ -z "${SUB:-}" ]; then echo "az account show failed: run 'az login' first" >&2; exit 1; fi
export SUB RG=rg-kotlin-identity-federation LOCATION=southeastasia
export KUBECONFIG="$(cygpath -m "$ROOT/.local/kubeconfig-aks" 2>/dev/null || echo "$ROOT/.local/kubeconfig-aks")"
export TF_IN_AUTOMATION=1
export TF_VAR_subscription_id="$SUB"
tf() { terraform -chdir=infra "$@"; }
