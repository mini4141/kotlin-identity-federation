#!/usr/bin/env bash
# SCIM 2.0 conformance smoke (RFC 7644 subset): create, get, filter, patch, group add, delete. Exits non-zero on a wrong status.
. "$(dirname "$0")/lib.sh"
TOK=$(token_cc scimsync "$SCIMSYNC_CLIENT_SECRET" scim)
FAILS=0
call() { # call <expected-status> <label> <method> <path> [json]
  local out code
  out=$(hcurl -w '\n%{http_code}' -X "$3" -H "Authorization: Bearer $TOK" -H 'Content-Type: application/scim+json' \
    ${5:+-d "$5"} "$HUB/scim/v2$4")
  code=$(tail -1 <<<"$out"); BODY=$(sed '$d' <<<"$out")
  if [ "$code" = "$1" ]; then echo "PASS $code $2"; else echo "FAIL $code (want $1) $2: $BODY"; FAILS=$((FAILS+1)); fi
  [ -n "$BODY" ] && echo "     $(cut -c1-220 <<<"$BODY")"
  return 0
}
id_of() { sed -E 's/.*"id":"([^"]+)".*/\1/' <<<"$BODY" | head -1; }

call 201 "create user smoke.user" POST /Users '{"schemas":["urn:ietf:params:scim:schemas:core:2.0:User"],"userName":"smoke.user","displayName":"Smoke User","emails":[{"value":"smoke@example.test","primary":true}]}'
UID_=$(id_of)
call 200 "get user by id" GET "/Users/$UID_"
call 200 "filter userName eq" GET '/Users?filter=userName%20eq%20%22smoke.user%22'
grep -q '"totalResults":1' <<<"$BODY" || { echo "FAIL filter returned $BODY"; FAILS=$((FAILS+1)); }
call 200 "patch active=false" PATCH "/Users/$UID_" '{"schemas":["urn:ietf:params:scim:api:messages:2.0:PatchOp"],"Operations":[{"op":"replace","path":"active","value":false}]}'
grep -q '"active":false' <<<"$BODY" || { echo "FAIL patch did not deactivate"; FAILS=$((FAILS+1)); }
call 201 "create group smoke-group with the user" POST /Groups "{\"schemas\":[\"urn:ietf:params:scim:schemas:core:2.0:Group\"],\"displayName\":\"smoke-group\",\"members\":[{\"value\":\"$UID_\"}]}"
GID=$(id_of)
echo "     OpenDJ: $(ldap_search '(cn=smoke-group)' uniqueMember | grep uniqueMember)"
call 400 "unsupported filter is rejected (invalidFilter)" GET '/Users?filter=emails%20co%20%22x%22'
call 204 "delete user" DELETE "/Users/$UID_"
call 404 "deleted user is gone" GET "/Users/$UID_"
call 204 "delete group" DELETE "/Groups/$GID"
echo "RESULT: $([ $FAILS = 0 ] && echo PASS || echo "FAIL ($FAILS)")"
exit $FAILS
