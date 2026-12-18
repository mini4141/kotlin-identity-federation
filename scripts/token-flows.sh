#!/usr/bin/env bash
# OAuth 2.0 / OIDC flows against the hub: discovery, JWKS, client credentials + protected API,
# authorization code + PKCE, introspection, revocation. Tokens are redacted in the output.
. "$(dirname "$0")/lib.sh"
U=${1:-asmith}
log "discovery: $(hcurl "$HUB/.well-known/openid-configuration" | sed -E 's/.*"issuer":"([^"]+)".*/issuer \1/')"
log "JWKS kids: $(hcurl "$HUB/oauth2/jwks" | grep -oE '"kid":"[^"]+"' | tr '\n' ' ')"
log "client credentials (reporting-service, scope reports.read)"
CC=$(token_cc reporting-service "$REPORTING_CLIENT_SECRET" reports.read)
echo "  token header: $(cut -d. -f1 <<<"$CC" | tr '_-' '/+' | base64 -d 2>/dev/null)"
echo "  GET $APP/api/report -> $(hcurl -H "Authorization: Bearer $CC" "$APP/api/report")"
echo "  GET $APP/api/report without a token -> HTTP $(hcurl -o "$NULL_OUT" -w '%{http_code}' "$APP/api/report")"
log "authorization code + PKCE for $U"
TJ=$(oidc_code_flow "$U" "$HR_INITIAL_PASSWORD")
echo "  $(redact <<<"$TJ" | cut -c1-260)"
AT=$(sed -E 's/.*"access_token":"([^"]+)".*/\1/' <<<"$TJ")
IDT=$(sed -E 's/.*"id_token":"([^"]+)".*/\1/' <<<"$TJ")
echo "  ID token claims: $(cut -d. -f2 <<<"$IDT" | tr '_-' '/+' | base64 -d 2>/dev/null)"
log "introspection: $(introspect "$AT" | cut -c1-160)"
log "revocation: HTTP $(hcurl -o "$NULL_OUT" -w '%{http_code}' -u "sample-app:$SAMPLE_APP_CLIENT_SECRET" --data-urlencode "token=$AT" "$HUB/oauth2/revoke")"
log "introspection after revocation: $(introspect "$AT")"
