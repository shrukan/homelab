#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/lib.sh"

echo "Initializing Uptime Kuma directories..."

# App data directory (SQLite database and uploads)
mkdir -p "${APPDATA_ROOT}/uptime-kuma/data"

# Apply ownership (important for Docker permissions), escalating only if needed
ensure_owner "${APPDATA_ROOT}/uptime-kuma"

echo "Done."
