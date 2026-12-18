#!/usr/bin/env bash
# Builds the Kotlin jars and the container images (tag kif/<name>:dev unless TAG/REGISTRY are set).
set -euo pipefail
cd "$(dirname "$0")/.."
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$PWD/.local/gradle}"
./gradlew --console=plain -q bootJar
REG=${REGISTRY:-kif}; TAG=${TAG:-dev}
docker build -q -t "$REG/hub:$TAG" -f hub/Dockerfile . >/dev/null
docker build -q -t "$REG/sample-app:$TAG" -f sample-app/Dockerfile . >/dev/null
docker build -q -t "$REG/openidm:$TAG" identity/openidm >/dev/null
docker build -q -t "$REG/scimsync:$TAG" scimsync >/dev/null
echo "built $REG/{hub,sample-app,openidm,scimsync}:$TAG"
