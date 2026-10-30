#!/bin/sh
# One-time Domibus configuration for the EU exchange (profile "exchange"), replacing the manual UI steps:
#   - uploads the PMode to each Domibus (Europe and national)
#   - creates the plugin user the dispatcher on that side logs in with
# Idempotent: a Domibus that already has a PMode or the plugin user is left as it is.
# Needed again only after the Domibus MySQL volumes are removed (docker compose down -v).
#
# Usage (from the repository root, with the stack running): sh scripts/domibus-setup.sh
set -eu

ADMIN_USER=${DOMIBUS_ADMIN_USER:-admin}
ADMIN_PASS=${DOMIBUS_ADMIN_PASS:-123456}
PLUGIN_PASS='Healthdata123456!'
COOKIES=$(mktemp)
trap 'rm -f "$COOKIES"' EXIT

xsrf() { awk '/XSRF-TOKEN/ {print $7}' "$COOKIES" | tail -1; }

# Domibus answers JSON with the ")]}'," anti-hijacking prefix; strip it before inspecting.
call() { # method url [curl args...]
  method=$1; url=$2; shift 2
  curl -s -f -b "$COOKIES" -c "$COOKIES" -X "$method" -H "X-XSRF-TOKEN: $(xsrf)" "$@" "$url" | sed "1s/^)]}',//"
}

setup() { # name base_url pmode_file plugin_user
  name=$1; base=$2; pmode=$3; user=$4
  echo "== $name Domibus ($base)"
  : > "$COOKIES"

  printf 'waiting for Domibus'
  i=0
  until curl -s -f -o /dev/null -c "$COOKIES" "$base/"; do
    i=$((i + 1)); [ $i -gt 60 ] && { echo " - not reachable, is the stack running with profile 'exchange'?"; exit 1; }
    printf '.'; sleep 5
  done
  echo

  call POST "$base/rest/security/authentication" -H 'Content-Type: application/json' \
    -d "{\"username\":\"$ADMIN_USER\",\"password\":\"$ADMIN_PASS\"}" > /dev/null \
    || { echo "admin login failed"; exit 1; }

  if call GET "$base/rest/pmode/current" | grep -q '"current":true'; then
    echo "PMode: already present, left as is"
  else
    call POST "$base/rest/pmode" -F "file=@$pmode" -F 'description=domibus-setup.sh' | grep -q 'successfully uploaded' \
      && echo "PMode: uploaded $pmode" || { echo "PMode upload failed"; exit 1; }
  fi

  if call GET "$base/rest/plugin/users?authType=BASIC" | grep -q "\"userName\":\"$user\""; then
    echo "plugin user $user: already present"
  else
    call PUT "$base/rest/plugin/users" -H 'Content-Type: application/json' \
      -d "[{\"userName\":\"$user\",\"password\":\"$PLUGIN_PASS\",\"authRoles\":\"ROLE_ADMIN\",\"active\":true,\"status\":\"NEW\",\"authenticationType\":\"BASIC\"}]" > /dev/null \
      && echo "plugin user $user: created" || { echo "plugin user creation failed"; exit 1; }
  fi
}

cd "$(dirname "$0")/.."
setup Europe   http://localhost:18080/domibus config/domibus/pmode-current-europe.xml   eur_user
setup national http://localhost:28080/domibus config/domibus/pmode-current-national.xml gre_user
echo "Done. Check the connection in either Domibus UI: Connection Monitoring > Send."
