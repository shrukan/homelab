#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/lib.sh"

echo "Initializing Profilarr directories..."

# App data directory (its database, including your customizations)
mkdir -p "${APPDATA_ROOT}/profilarr/config"

# Apply ownership (important for Docker permissions), escalating only if needed
ensure_owner "${APPDATA_ROOT}/profilarr"

echo "Done."
