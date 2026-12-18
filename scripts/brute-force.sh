#!/usr/bin/env bash
# Scripted brute force: 6 wrong passwords on the hub form in a few seconds, then wait for the Prometheus alert to fire.
. "$(dirname "$0")/lib.sh"
PROM=${PROM_URL:-http://127.0.0.1:9090}
for i in 1 2 3 4 5 6; do
  jar=$(mktemp)
  csrf=$(hcurl -c "$jar" -b "$jar" "$HUB/login" | grep -o 'name="_csrf" value="[^"]*"' | cut -d'"' -f4)
  loc=$(hcurl -c "$jar" -b "$jar" -o "$NULL_OUT" -w '%{redirect_url}' --data-urlencode username=asmith \
    --data-urlencode "password=wrong-$i" --data-urlencode "_csrf=$csrf" "$HUB/login")
  echo "attempt $i -> ${loc#$HUB}"; rm -f "$jar"
done
log "waiting for BruteForceLoginFailures in Prometheus"
for _ in $(seq 1 30); do
  a=$(curl -s "$PROM/api/v1/alerts")
  if grep -q '"alertname":"BruteForceLoginFailures".*"state":"firing"' <<<"$a"; then
    log "alert firing: $(grep -oE '"summary":"[^"]+"' <<<"$a" | head -1)"; exit 0
  fi
  sleep 5
done
log "alert did not fire"; exit 1
