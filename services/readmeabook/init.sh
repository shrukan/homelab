#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/lib.sh"

echo "Initializing ReadMeABook directories..."

# App data directories (writable state)
mkdir -p \
	"${APPDATA_ROOT}/readmeabook/config" \
	"${APPDATA_ROOT}/readmeabook/redis" \
	"${APPDATA_ROOT}/readmeabook/postgres"
ensure_owner "${APPDATA_ROOT}/readmeabook"

echo "Done."
