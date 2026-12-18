#!/usr/bin/env bash
# Demo data: reconcile hr/employees.csv into OpenDJ, then provision the people into the hub over SCIM.
. "$(dirname "$0")/lib.sh"
hr_publish
log "reconcile: $(recon)"
scimsync push
