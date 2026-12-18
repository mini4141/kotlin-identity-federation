#!/usr/bin/env bash
# Adds signing-key-N+1 and restarts the hub: JWKS then lists both keys and new tokens carry the new kid.
. "$(dirname "$0")/lib.sh"
ROTATE=1 bash scripts/gen-local-secrets.sh
if [ "$MODE" = compose ]; then
  dc restart hub >/dev/null
  timeout 300 bash -c "until [ \"\$(docker inspect -f '{{.State.Health.Status}}' kif-hub-1)\" = healthy ]; do sleep 5; done"
fi
log "JWKS kids: $(hcurl "$HUB/oauth2/jwks" | grep -oE '"kid":"[^"]+"' | tr '\n' ' ')"
