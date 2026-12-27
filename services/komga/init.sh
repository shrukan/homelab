#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=../../scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/lib.sh"

echo "Initializing Komga directories..."

# Media directories (read-only library)
mkdir -p \
	"${MEDIA_ROOT}/Library/Comics" \
	"${MEDIA_ROOT}/Library/Mangas"

# App data directories (writable state)
mkdir -p \
	"${APPDATA_ROOT}/komga/config" \
	"${APPDATA_ROOT}/komf/config"

# Apply ownership (important for Docker permissions), escalating only if needed
ensure_owner "${APPDATA_ROOT}/komga" "${APPDATA_ROOT}/komf"

# Komf does not start without a configuration; an existing one is kept
if [ ! -e "${APPDATA_ROOT}/komf/config/application.yml" ]; then
	install -m 600 "$(dirname "${BASH_SOURCE[0]}")/komf.yml" "${APPDATA_ROOT}/komf/config/application.yml"
	ensure_owner "${APPDATA_ROOT}/komf"
fi

echo "Done."
