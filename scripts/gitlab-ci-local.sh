#!/usr/bin/env bash
# Runs .gitlab-ci.yml locally with gitlab-ci-local. On Windows it runs inside a Linux container (needs rsync and
# the Docker socket); the repo is mounted at the path the Docker Desktop daemon sees, so job bind mounts resolve.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -n "${MSYSTEM:-}" ]; then
  P="/run/desktop/mnt/host/$(pwd | sed -E 's#^/([a-z])/#\1/#')"
  MSYS_NO_PATHCONV=1 docker run --rm --label kif=gitlab-ci-local -v /var/run/docker.sock:/var/run/docker.sock -v "$P:$P" -w "$P" \
    node:24-bookworm bash -c 'apt-get -qq update >/dev/null && apt-get -qq install -y rsync docker.io >/dev/null 2>&1;
      git config --global --add safe.directory "$PWD"; npx --yes gitlab-ci-local@4.78.0 "$@"' _ "$@"
else
  npx --yes gitlab-ci-local@4.78.0 "$@"
fi
