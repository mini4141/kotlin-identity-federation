#!/usr/bin/env bash
# The Helm chart on kind: cluster "kif", images loaded from the local Docker, chart installed, OpenAM configured,
# then the joiner-leaver headline with MODE=k8s through port-forwards. KEEP=1 leaves the cluster running.
. "$(dirname "$0")/lib.sh"
. scripts/k8s-common.sh
export MODE=k8s
OUT=${OUT:-proof/phase1-local/logs}
kind get clusters 2>/dev/null | grep -qx kif || kind create cluster --name kif --wait 120s
kubectl config use-context kind-kif >/dev/null
for i in hub sample-app openidm scimsync; do kind load docker-image --name kif "kif/$i:dev"; done
for i in openidentityplatform/openam:16.1.4 openidentityplatform/opendj:5.2.1 postgres:16.11-alpine \
         otel/opentelemetry-collector-contrib:0.141.0 prom/prometheus:v3.8.0 grafana/grafana:12.3.0; do
  docker image inspect "$i" >/dev/null 2>&1 || docker pull -q "$i"; kind load docker-image --name kif "$i"; done
kubectl create namespace kif --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kc create secret generic idhub-secrets --from-env-file=.local/.env --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kc create secret generic idhub-signing-keys --from-file=.local/keys --dry-run=client -o yaml | kubectl apply -f - >/dev/null
chart_files
helm upgrade --install idhub charts/idhub -n kif --set openamClusterIP=10.96.100.100 --wait=false
wait_rollout
k8s_configure
stop_port_forwards; port_forwards hub:9000:9000 sample-app:8081:8081 openam:8080:8080
{
  echo "# helm status"; helm status idhub -n kif | sed -n 1,8p
  echo; echo "# helm list"; helm list -n kif
} > "$OUT/helm-status.txt"
kc get pods -o wide > "$OUT/kubectl-pods.txt"
bash scripts/joiner-leaver.sh 2>&1 | redact | tee "$OUT/kind-joiner-leaver.txt"
stop_port_forwards
[ "${KEEP:-0}" = 1 ] || kind delete cluster --name kif
