#!/usr/bin/env bash
# Stops the local stack. PURGE=1 also deletes its volumes and images.
. "$(dirname "$0")/lib.sh"
if [ "${PURGE:-0}" = 1 ]; then dc --profile tools down -v --rmi local --remove-orphans; else dc --profile tools down; fi
