#!/usr/bin/env bash
set -euo pipefail

# Makes Docker depend on the MEDIA_ROOT mount. Without this, Docker starts at
# boot even when the share could not be mounted, and every container gets the
# empty directory underneath it: the apps then see the library as deleted.
#
# With it, Docker does not start until MEDIA_ROOT is mounted, so if the share
# is unreachable at boot no container runs. Any docker command starts Docker,
# and with it the mount, again; so does the nightly backup.

: "${MEDIA_ROOT:?not set, see .env.example}"

if ! findmnt --fstab -n "${MEDIA_ROOT}" >/dev/null; then
	echo "${MEDIA_ROOT} is not in /etc/fstab, so there is nothing to wait for."
	exit 0
fi

dropin=/etc/systemd/system/docker.service.d/require-media.conf
sudo mkdir -p "$(dirname "${dropin}")"
printf '%s\n' \
	'# Installed by the homelab repository: task docker:require-media' \
	'[Unit]' \
	"RequiresMountsFor=${MEDIA_ROOT}" | sudo tee "${dropin}" >/dev/null
sudo systemctl daemon-reload

echo "Docker now waits for ${MEDIA_ROOT}:"
systemctl show docker.service -p RequiresMountsFor
