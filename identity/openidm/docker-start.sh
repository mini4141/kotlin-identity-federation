#!/usr/bin/env bash
# Fill the LDAP host and bind password into the connector config, then start OpenIDM.
set -euo pipefail
f=/opt/openidm/conf/provisioner.openicf-ldap.json
sed -i "s|__LDAP_HOST__|${LDAP_HOST:-opendj}|; s|__LDAP_PASSWORD__|${LDAP_PASSWORD:?LDAP_PASSWORD not set}|" "$f"
exec /opt/openidm/startup.sh "$@"
