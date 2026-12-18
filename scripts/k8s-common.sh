#!/usr/bin/env bash
# Helpers shared by kind-helm.sh and deploy.sh (sourced after lib.sh).
chart_files() { cp hr/employees.csv charts/idhub/files/employees.csv; }

wait_rollout() {
  for d in opendj; do kc rollout status statefulset/$d --timeout=600s; done
  for d in openam openidm hub sample-app otel-collector prometheus grafana; do kc rollout status deploy/$d --timeout=900s; done
}

# After the pods are up: OpenAM install + SAML, OpenDJ seed (no-op after OpenAM), HR reconcile and SCIM provisioning.
k8s_configure() {
  bash scripts/configure-openam.sh
  kc exec -i opendj-0 -- /opt/opendj/bin/ldapmodify -h localhost -p 1389 -D "cn=Directory Manager" -w "$LDAP_PASSWORD" -a -c \
    < identity/opendj/seed.ldif >/dev/null 2>&1 || true
  # the hub caches the IdP registration on first success: make sure it has loaded now that OpenAM exists
  kc exec deploy/hub -- wget -qO- http://127.0.0.1:9000/saml2/service-provider-metadata/openam >/dev/null
  bash scripts/seed.sh
}

# Local port-forwards so *.example.test:<port> on 127.0.0.1 reaches the cluster (kind, and Grafana/Prometheus on AKS).
port_forwards() { # port_forwards svc:local:remote ...
  for spec in "$@"; do
    IFS=: read -r svc lp rp <<<"$spec"
    kc port-forward "svc/$svc" "$lp:$rp" >/dev/null 2>&1 &
    echo $! >> .local/port-forward.pids
  done
  sleep 4
}
stop_port_forwards() { [ -f .local/port-forward.pids ] && xargs -r kill < .local/port-forward.pids 2>/dev/null; rm -f .local/port-forward.pids; }
