#!/usr/bin/env bash
# Shared helpers. MODE=compose (default, docker compose) or MODE=k8s (kind or AKS, namespace kif).
# HOST_IP (default 127.0.0.1) and per-host *_IP variables say where *.example.test names resolve.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
export MSYS_NO_PATHCONV=1
[ -f "$ROOT/.local/.env" ] || bash "$ROOT/scripts/gen-local-secrets.sh" >/dev/null
set -a; . "$ROOT/.local/.env"; set +a
MODE=${MODE:-compose}
NS=${NS:-kif}
HUB=http://hub.example.test:9000
NULL_OUT=$([ -n "${MSYSTEM:-}" ] && echo NUL || echo /dev/null) # Windows curl cannot write to /dev/null with path conversion off
APP=http://app.example.test:8081
HUB_IP=${HUB_IP:-${HOST_IP:-127.0.0.1}}
APP_IP=${APP_IP:-${HOST_IP:-127.0.0.1}}
OPENAM_IP=${OPENAM_IP:-${HOST_IP:-127.0.0.1}}
RESOLVE=(--resolve "hub.example.test:9000:$HUB_IP" --resolve "app.example.test:8081:$APP_IP")
export HOST_RULES="MAP hub.example.test $HUB_IP, MAP app.example.test $APP_IP, MAP openam.example.test $OPENAM_IP"

log() { echo "[$(date -u +%H:%M:%S)] $*"; }
dc() { docker compose --env-file .local/.env "$@"; }
kc() { kubectl -n "$NS" "$@"; }
hcurl() { curl -sS "${RESOLVE[@]}" "$@"; }

idm() { # idm <method> <path>: OpenIDM REST (internal only)
  local h=(-H "X-OpenIDM-Username: openidm-admin" -H "X-OpenIDM-Password: openidm-admin")
  if [ "$MODE" = compose ]; then curl -s "${h[@]}" -X "$1" "http://127.0.0.1:8090/openidm/$2"
  else kc exec deploy/openidm -- curl -s "${h[@]}" -X "$1" "http://127.0.0.1:8080/openidm/$2"; fi
}
recon() { idm POST "recon?_action=recon&mapping=hr_ldap&waitForCompletion=true"; echo; }

hr_publish() { # compose bind-mounts hr/; on Kubernetes the file is copied into the OpenIDM pod
  [ "$MODE" = compose ] && return 0
  kc exec -i deploy/openidm -- sh -c 'cat > /opt/openidm/hr/employees.csv' < hr/employees.csv
}

ldap_search() { # ldap_search <filter> [attrs...]
  local f=$1; shift
  local cmd=(/opt/opendj/bin/ldapsearch -h localhost -p 1389 -D "cn=Directory Manager" -w "$LDAP_PASSWORD" -b dc=example,dc=com "$f" "$@")
  if [ "$MODE" = compose ]; then docker exec kif-opendj-1 "${cmd[@]}"; else kc exec opendj-0 -- "${cmd[@]}"; fi
}

scimsync() { # scimsync push|diff
  if [ "$MODE" = compose ]; then dc run --rm -q scimsync "$1" 2>/dev/null
  else
    local job="scimsync-$1-$(date +%s)"
    kc create job "$job" --from=cronjob/scimsync >/dev/null
    kc patch job "$job" --type=json -p "[{\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/0/args\",\"value\":[\"$1\"]}]" >/dev/null 2>&1 || true
    kc wait --for=condition=complete "job/$job" --timeout=120s >/dev/null
    kc logs "job/$job"
  fi
}

token_cc() { # token_cc <client> <secret> <scope>
  hcurl -u "$1:$2" -d grant_type=client_credentials -d "scope=$3" "$HUB/oauth2/token" | sed -E 's/.*"access_token":"([^"]+)".*/\1/'
}

introspect() { hcurl -u "sample-app:$SAMPLE_APP_CLIENT_SECRET" --data-urlencode "token=$1" "$HUB/oauth2/introspect"; }

# Authorization code + PKCE with curl, as the sample app would do it; prints the token response JSON.
oidc_code_flow() { # oidc_code_flow <user> <password>
  local jar; jar=$(mktemp)
  local verifier challenge redirect auth csrf loc code
  verifier=$(openssl rand -base64 48 | tr '+/' '-_' | tr -d '=\n' | cut -c1-64)
  challenge=$(printf %s "$verifier" | openssl dgst -sha256 -binary | base64 | tr '+/' '-_' | tr -d '=\n')
  redirect="$APP/login/oauth2/code/hub"
  auth="$HUB/oauth2/authorize?response_type=code&client_id=sample-app&scope=openid%20profile%20email&state=s1"
  auth+="&redirect_uri=$(printf %s "$redirect" | sed 's/:/%3A/g; s#/#%2F#g')&code_challenge=$challenge&code_challenge_method=S256"
  hcurl -c "$jar" -b "$jar" -o "$NULL_OUT" "$auth"
  csrf=$(hcurl -c "$jar" -b "$jar" "$HUB/login" | grep -o 'name="_csrf" value="[^"]*"' | cut -d'"' -f4)
  hcurl -c "$jar" -b "$jar" -o "$NULL_OUT" --data-urlencode "username=$1" --data-urlencode "password=$2" --data-urlencode "_csrf=$csrf" "$HUB/login"
  loc=$(hcurl -c "$jar" -b "$jar" -o "$NULL_OUT" -w '%{redirect_url}' "$auth")
  rm -f "$jar"
  code=$(sed -n 's/.*[?&]code=\([^&]*\).*/\1/p' <<<"$loc")
  [ -n "$code" ] || { echo "no authorization code (redirect: ${loc:-none})" >&2; return 1; }
  hcurl -u "sample-app:$SAMPLE_APP_CLIENT_SECRET" -d grant_type=authorization_code --data-urlencode "code=$code" \
    --data-urlencode "redirect_uri=$redirect" -d "code_verifier=$verifier" "$HUB/oauth2/token"
}

e2e() { # e2e <spec> [env...]: Playwright from tests/e2e
  (cd tests/e2e && env "${@:2}" E2E_PASSWORD="$HR_INITIAL_PASSWORD" APP_URL="$APP" npx playwright test "$1" --reporter=list)
}

redact() { sed -E "s/$HR_INITIAL_PASSWORD/<redacted>/g; s/\"refresh_token\":\"[^\"]+\"/\"refresh_token\":\"<redacted>\"/g; s/eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/<jwt>/g"; }
