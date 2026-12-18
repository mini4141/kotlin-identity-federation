#!/usr/bin/env bash
# Runs identity/openam/configure.sh inside the OpenAM container or pod (idempotent).
. "$(dirname "$0")/lib.sh"
envs=(AM_ADMIN_PASSWORD="$AM_ADMIN_PASSWORD" AM_LDAP_PASSWORD="$AM_LDAP_PASSWORD" LDAP_PASSWORD="$LDAP_PASSWORD"
      SP_METADATA_URL=http://hub:9000/saml2/service-provider-metadata/openam)
if [ "$MODE" = compose ]; then
  docker exec -i $(printf -- '-e %s ' "${envs[@]}") kif-openam-1 bash -s < <(tr -d "\r" < identity/openam/configure.sh)
else
  kc exec -i deploy/openam -- env "${envs[@]}" bash -s < <(tr -d "\r" < identity/openam/configure.sh)
fi 2>&1 | grep -E '^\[openam-configure\]|rror'
