#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/lib.sh"

echo "Initializing Beszel directories..."

# Hub: database with the history, users and alert settings
mkdir -p "${APPDATA_ROOT}/beszel/hub"
# Agent: its identity, so the hub recognizes it after a restart
mkdir -p "${APPDATA_ROOT}/beszel/agent"

# Apply ownership (important for Docker permissions), escalating only if needed
ensure_owner "${APPDATA_ROOT}/beszel"

echo "Done."
