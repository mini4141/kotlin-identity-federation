#!/usr/bin/env bash
# Runs INSIDE the OpenAM container (docker exec / kubectl exec ... bash -s < configure.sh).
# 1. headless install with OpenDJ as the user store, 2. hosted SAML IdP, 3. Groovy-scripted auth chain,
# 4. the hub imported as a remote SAML SP. Every step is skipped when already done, so it is safe to re-run.
# Env: AM_ADMIN_PASSWORD AM_LDAP_PASSWORD LDAP_HOST LDAP_PASSWORD SERVER_URL SP_METADATA_URL
set -euo pipefail
: "${AM_ADMIN_PASSWORD:?}" "${AM_LDAP_PASSWORD:?}" "${LDAP_PASSWORD:?}" "${SP_METADATA_URL:?}"
LDAP_HOST=${LDAP_HOST:-opendj}
SERVER_URL=${SERVER_URL:-http://openam.example.test:8080}
AM="$SERVER_URL/openam"
ENTITY="$AM"
log() { echo "[openam-configure] $*"; }

if [ ! -f "$OPENAM_DATA_DIR/boot.json" ]; then
  log "installing (user store ldap://$LDAP_HOST:1389)"
  cd /usr/openam/ssoconfiguratortools
  cat > /tmp/conf.file <<EOF
ACCEPT_LICENSES=true
SERVER_URL=$SERVER_URL
DEPLOYMENT_URI=/$OPENAM_PATH
BASE_DIR=$OPENAM_DATA_DIR
locale=en_US
PLATFORM_LOCALE=en_US
AM_ENC_KEY=
ADMIN_PWD=$AM_ADMIN_PASSWORD
AMLDAPUSERPASSWD=$AM_LDAP_PASSWORD
COOKIE_DOMAIN=example.test
DATA_STORE=embedded
DIRECTORY_SSL=SIMPLE
DIRECTORY_SERVER=localhost
DIRECTORY_PORT=50389
DIRECTORY_ADMIN_PORT=5444
DIRECTORY_JMX_PORT=1689
ROOT_SUFFIX=dc=openam,dc=example,dc=test
DS_DIRMGRDN=cn=Directory Manager
DS_DIRMGRPASSWD=$AM_LDAP_PASSWORD
USERSTORE_TYPE=LDAPv3ForOpenDS
USERSTORE_SSL=SIMPLE
USERSTORE_HOST=$LDAP_HOST
USERSTORE_PORT=1389
USERSTORE_SUFFIX=dc=example,dc=com
USERSTORE_MGRDN=cn=Directory Manager
USERSTORE_PASSWD=$LDAP_PASSWORD
EOF
  java -jar openam-configurator-tool*.jar --file /tmp/conf.file
  rm -f /tmp/conf.file
else
  log "already installed"
fi

BIN=/usr/openam/ssoadmintools/openam/bin
if [ ! -x "$BIN/ssoadm" ]; then
  (cd /usr/openam/ssoadmintools && ./setup -p "$OPENAM_DATA_DIR" --acceptLicense >/dev/null)
fi
cd "$BIN"
rm -f pwd.txt; umask 077; printf '%s' "$AM_ADMIN_PASSWORD" > pwd.txt; chmod 400 pwd.txt
ssoadm() { ./ssoadm "$@" --adminid amadmin --password-file pwd.txt; }

# The data store's DN cache keeps a deleted user's DN as missing, so a leaver who rejoins could not sign in.
ssoadm update-datastore -e / -m OpenDJ -a sun-idrepo-ldapv3-dncache-enabled=false >/dev/null

TOKEN=$(curl -sf -X POST -H 'Content-Type: application/json' -H 'X-OpenAM-Username: amadmin' \
  -H "X-OpenAM-Password: $AM_ADMIN_PASSWORD" -d '{}' "$AM/json/authenticate?authIndexType=service&authIndexValue=adminconsoleservice" | sed -E 's/.*"tokenId":"([^"]+)".*/\1/')

# Groovy server-side auth script: only HR-managed people (with an employeeNumber) may sign in.
if ! curl -sf -H "iPlanetDirectoryPro: $TOKEN" "$AM/json/scripts?_queryFilter=name%20eq%20%22hr-only%22" | grep -q '"name":"hr-only"'; then
  log "creating Groovy auth script hr-only"
  SCRIPT_B64=$(base64 -w0 <<'GROOVY'
// OpenAM Scripted auth module (server side, Groovy): allow only directory entries that came from HR.
def emp = idRepository.getAttribute(username, "employeeNumber")
if (emp != null && !emp.isEmpty()) {
    logger.message("hr-only: " + username + " has employeeNumber " + emp.iterator().next())
    authState = SUCCESS
} else {
    logger.error("hr-only: " + username + " is not HR-managed")
    authState = FAILED
}
GROOVY
)
  SCRIPT_ID=$(curl -sf -X POST -H "iPlanetDirectoryPro: $TOKEN" -H 'Content-Type: application/json' \
    "$AM/json/scripts?_action=create" \
    -d "{\"name\":\"hr-only\",\"script\":\"$SCRIPT_B64\",\"language\":\"GROOVY\",\"context\":\"AUTHENTICATION_SERVER_SIDE\",\"description\":\"HR-managed users only\"}" \
    | sed -E 's/.*"_id":"([^"]+)".*/\1/')
  ssoadm create-auth-instance -e / -m hrOnly -t Scripted
  ssoadm update-auth-instance -e / -m hrOnly -a "iplanet-am-auth-scripted-server-script=$SCRIPT_ID" \
    "iplanet-am-auth-scripted-client-script-enabled=false" "iplanet-am-auth-scripted-auth-level=0"
  ssoadm create-auth-cfg -e / -m hrChain
  ssoadm add-auth-cfg-entr -e / -m hrChain -o DataStore -c REQUIRED
  ssoadm add-auth-cfg-entr -e / -m hrChain -o hrOnly -c REQUIRED
  ssoadm set-realm-svc-attrs -e / -s iPlanetAMAuthService -a iplanet-am-auth-org-config=hrChain
fi

if ! ssoadm list-cots -e / | grep -q federation; then
  ssoadm create-cot -e / -t federation
fi

if ! ssoadm list-entities -e / | grep -q "$ENTITY"; then
  log "creating hosted IdP $ENTITY"
  ssoadm create-metadata-templ --entityid "$ENTITY" --identityprovider /idp --idpscertalias test --meta-data-file idp-metadata.xml --extended-data-file idp-extended.xml
  sed -i '/<Attribute name="attributeMap">/{N;s|<Attribute name="attributeMap">\s*</Attribute>|<Attribute name="attributeMap">\n  <Value>uid=uid</Value>\n  <Value>mail=mail</Value>\n  <Value>cn=cn</Value>\n  <Value>employeeNumber=employeeNumber</Value>\n</Attribute>|}' idp-extended.xml
  ssoadm import-entity -e / -t federation -m idp-metadata.xml -x idp-extended.xml
fi

SP_ENTITY=$(curl -sf "$SP_METADATA_URL" | grep -o 'entityID="[^"]*"' | head -1 | cut -d'"' -f2)
if [ -n "$SP_ENTITY" ] && ! ssoadm list-entities -e / | grep -q "$SP_ENTITY"; then
  log "importing remote SP $SP_ENTITY"
  curl -sf "$SP_METADATA_URL" > sp-metadata.xml
  ssoadm import-entity -e / -t federation -m sp-metadata.xml
fi
rm -f pwd.txt
log "done: IdP metadata at $AM/saml2/jsp/exportmetadata.jsp?entityid=$ENTITY"
