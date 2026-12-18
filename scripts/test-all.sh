#!/usr/bin/env bash
# Every local test layer; exits non-zero on the first failing layer. OUT=<dir> keeps the reports (default build/test-all).
# Needs the compose stack (scripts/dev-up.sh) for the SCIM smoke, Playwright and joiner-leaver layers.
. "$(dirname "$0")/lib.sh"
OUT=${OUT:-build/test-all}; mkdir -p "$OUT"
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$ROOT/.local/gradle}"
step() { log "== $1"; }

step "Kotlin unit + Testcontainers integration (JUnit 5, MockK, PostgreSQL, OpenDJ)"
./gradlew --console=plain -q :hub:test :sample-app:test
cp hub/build/test-results/test/*.xml "$OUT/"
grep -hoE '<testsuite name="[^"]+" tests="[0-9]+" skipped="[0-9]+" failures="[0-9]+" errors="[0-9]+"' hub/build/test-results/test/*.xml

step "Go tests (scimsync)"
(cd scimsync && GOTOOLCHAIN=local GOMODCACHE="$(cygpath -m "$ROOT/.local/go/mod" 2>/dev/null || echo "$ROOT/.local/go/mod")" GOCACHE="$(cygpath -m "$ROOT/.local/go/cache" 2>/dev/null || echo "$ROOT/.local/go/cache")" go test -v ./... ) | tee "$OUT/go-test.txt"

step "SCIM 2.0 conformance smoke"
bash scripts/scim-smoke.sh | tee "$OUT/scim-smoke.txt"

step "Playwright: SAML and OIDC logins"
(cd tests/e2e && E2E_PASSWORD="$HR_INITIAL_PASSWORD" JUNIT_FILE="$(pwd)/test-results/junit-login.xml" npx playwright test login.spec.ts --reporter=list,junit) \
  | tee "$OUT/playwright-login.txt"
cp tests/e2e/test-results/junit-login.xml "$OUT/playwright-junit.xml" 2>/dev/null || true

step "Headline: joiner and leaver"
bash scripts/joiner-leaver.sh | redact | tee "$OUT/joiner-leaver.txt"
log "ALL LAYERS PASSED"
