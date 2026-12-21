#!/usr/bin/env bash
set -euo pipefail

# Backs up what would have to be put back by hand: the state each application
# built up under APPDATA_ROOT, .env.local, and whatever BACKUP_EXTRA_PATHS adds.
# Anything a service fetches or generates by itself is excluded, see
# backup-excludes.txt.
#
# Containers using APPDATA_ROOT are stopped during the snapshot. Most keep their
# state in SQLite, and copying those files while they are being written can
# produce a snapshot that restores corrupt.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXCLUDE_FILE="${REPO_ROOT}/scripts/backup-excludes.txt"
TAG=homelab

KEEP_DAILY="${BACKUP_KEEP_DAILY:-7}"
KEEP_WEEKLY="${BACKUP_KEEP_WEEKLY:-4}"
KEEP_MONTHLY="${BACKUP_KEEP_MONTHLY:-6}"

usage() {
	cat <<-EOF
		Usage: ${0##*/} [command]

		Commands:
		  backup     Stop containers, snapshot, restart, prune old snapshots (default)
		  init       Create the restic repository (run once)
		  check      Verify repository integrity
		  snapshots  List existing snapshots
		  restore    Restore a snapshot: restore <snapshot-id> <target-dir>
		  install    Schedule the backup nightly with systemd (asks for sudo)
	EOF
}

require_env() {
	: "${RESTIC_REPOSITORY:?not set, see .env.example}"
	if [ -z "${RESTIC_PASSWORD:-}" ] && [ -z "${RESTIC_PASSWORD_FILE:-}" ]; then
		echo "Error: set RESTIC_PASSWORD_FILE (or RESTIC_PASSWORD), see .env.example" >&2
		exit 1
	fi
	command -v restic >/dev/null || {
		echo "Error: restic is not installed" >&2
		exit 1
	}
}

# Every running container that mounts something under APPDATA_ROOT, including
# those not managed by this repository.
appdata_containers() {
	local ids
	ids="$(docker ps -q)"
	[ -n "${ids}" ] || return 0
	# shellcheck disable=SC2086 # one argument per id
	docker inspect --format '{{range .Mounts}}{{$.Name}}{{"\t"}}{{.Source}}{{"\n"}}{{end}}' ${ids} |
		ROOT="${APPDATA_ROOT%/}/" awk -F '\t' 'index($2 "/", ENVIRON["ROOT"]) == 1 { sub("^/", "", $1); print $1 }' |
		sort -u
}

STOPPED=()

# Monitoring containers go down before everything else and come back after it,
# so they neither see services being stopped nor check them while they boot.
MONITORS="${BACKUP_MONITOR_CONTAINERS:-uptime-kuma}"
MONITOR_DELAY="${BACKUP_MONITOR_DELAY:-60}"

is_monitor() {
	[[ " ${MONITORS} " == *" $1 "* ]]
}

restart_containers() {
	local name monitors=()
	for name in ${STOPPED[@]+"${STOPPED[@]}"}; do
		if is_monitor "${name}"; then
			monitors+=("${name}")
			continue
		fi
		echo "Starting ${name}..."
		docker start "${name}" >/dev/null || echo "WARNING: could not start ${name}" >&2
	done
	if [ "${#monitors[@]}" -gt 0 ]; then
		echo "Waiting ${MONITOR_DELAY}s for the services to boot..."
		sleep "${MONITOR_DELAY}"
		for name in "${monitors[@]}"; do
			echo "Starting ${name}..."
			docker start "${name}" >/dev/null || echo "WARNING: could not start ${name}" >&2
		done
	fi
	STOPPED=()
}

# Reports the outcome to the Uptime Kuma push monitor in BACKUP_PUSH_URL, if
# set. Uptime Kuma is stopped for the snapshot like every container using
# APPDATA_ROOT and may still be starting, so the report is retried for a
# minute. It only warns when it fails: a good backup stays a good backup.
report() {
	[ -n "${BACKUP_PUSH_URL:-}" ] || return 0
	curl -fsS -o /dev/null -G --max-time 10 --retry 12 --retry-delay 5 --retry-all-errors \
		--data-urlencode "status=$1" --data-urlencode "msg=$2" "${BACKUP_PUSH_URL}" ||
		echo "WARNING: could not report the backup to ${BACKUP_PUSH_URL%%/api/push/*}" >&2
}

# Runs on any exit of a backup, including failure: containers first, so a
# broken backup never leaves the lab switched off, then the report.
finish() {
	local rc=$?
	restart_containers
	if [ "${rc}" -eq 0 ]; then
		report up OK
	else
		report down "backup failed with exit code ${rc}, see journalctl -u homelab-backup"
	fi
}

do_backup() {
	local names name path
	local paths=("${APPDATA_ROOT:?not set, see .env.example}")
	local extra=()

	# Two runs at once would restart containers under each other.
	exec 9<"${BASH_SOURCE[0]}"
	flock -n 9 || {
		echo "Error: a backup is already running" >&2
		exit 1
	}
	trap finish EXIT
	trap 'exit 130' INT
	trap 'exit 143' TERM

	# Gitignored, so this is usually the only copy in existence.
	[ ! -f "${REPO_ROOT}/.env.local" ] || paths+=("${REPO_ROOT}/.env.local")
	IFS=: read -ra extra <<<"${BACKUP_EXTRA_PATHS:-}"
	paths+=(${extra[@]+"${extra[@]}"})

	# Find out what cannot work before stopping anything.
	for path in "${paths[@]}"; do
		[ -e "${path}" ] || {
			echo "Error: ${path} does not exist" >&2
			exit 1
		}
	done
	restic cat config >/dev/null
	restic unlock # only locks left behind by a crashed run
	names="$(appdata_containers)"

	# Monitors first, see MONITORS.
	names="$(for name in ${names}; do is_monitor "${name}" && echo "0 ${name}" || echo "1 ${name}"; done | sort | cut -d' ' -f2)"
	for name in ${names}; do
		echo "Stopping ${name}..."
		STOPPED+=("${name}")
		docker stop -t 60 "${name}" >/dev/null
	done

	echo "Backing up..."
	restic backup --tag "${TAG}" --exclude-file "${EXCLUDE_FILE}" "${paths[@]}"

	# Containers are back up before pruning, which needs no consistency.
	restart_containers

	echo "Pruning old snapshots..."
	restic forget --tag "${TAG}" \
		--keep-daily "${KEEP_DAILY}" \
		--keep-weekly "${KEEP_WEEKLY}" \
		--keep-monthly "${KEEP_MONTHLY}" \
		--prune

	echo "Done."
}

# Runs as the calling user, who needs access to docker and APPDATA_ROOT.
do_install() {
	local unit
	for unit in homelab-backup.service homelab-backup.timer; do
		sed -e "s|@REPO_ROOT@|${REPO_ROOT}|g" -e "s|@USER@|$(id -un)|g" \
			"${REPO_ROOT}/scripts/systemd/${unit}" |
			sudo tee "/etc/systemd/system/${unit}" >/dev/null
	done
	sudo systemctl daemon-reload
	sudo systemctl enable --now homelab-backup.timer
	systemctl list-timers --no-pager homelab-backup.timer
}

main() {
	local cmd="${1:-backup}"
	case "${cmd}" in
		backup)
			require_env
			do_backup
			;;
		init)
			require_env
			restic init
			;;
		check)
			require_env
			restic check --read-data-subset=5%
			;;
		snapshots)
			require_env
			restic snapshots --tag "${TAG}"
			;;
		restore)
			require_env
			[ $# -eq 3 ] || {
				echo "Usage: ${0##*/} restore <snapshot-id> <target-dir>" >&2
				exit 1
			}
			restic restore "$2" --target "$3"
			;;
		install)
			require_env
			do_install
			;;
		-h | --help | help)
			usage
			;;
		*)
			usage >&2
			exit 1
			;;
	esac
}

main "$@"
