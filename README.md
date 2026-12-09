# homelab

This repository contains the configuration files and scripts for my homelab setup,
consisting of various containers.

## Contents

* `services/`: All service related files such as compose and initialization script.
* `scripts/`: Maintenance scripts and the systemd units that schedule them.
* `.github/dependabot.yml`: Proposes a pull request when a newer image version is
  published. A new service directory has to be added to its list, and to the
  `includes` in `Taskfile.yml`.

## Services

Following services are available

* Audiobookshelf: (Audio-)book and comic management.
* Sabnzbd: NZB downloader.
* Arr-Stack: Multiple Arr apps for tv-show and movie management.
* Plex: Tool for watching movies and TV shows.

## Getting Started

This repository uses Task as a command runner. It is possible to deploy and execute all the scripts without using
Task, but since a lot of the files are using environment variables it is necessary to export the `.env.local` file beforehand.

1. **Clone the Repository:**

    ```bash
    git clone https://github.com/shrukan/homelab.git
    cd homelab 
    ```

2. **Configure:** create `.env.local` from `.env.example`. Only the
   *Required* block has to be filled in: `PUID`, `PGID` and the three root
   directories. Everything else has a default, shown commented out; uncomment
   a line only to change it. A missing required value stops `docker compose`
   with a message naming it, instead of mounting an empty path.

3. **Initialize each service once:** `task SERVICE:init`, e.g. `task sabnzbd:init`.
   It creates the directories and makes sure they belong to `PUID:PGID`,
   asking for `sudo` only when the ownership is actually wrong. Run it again
   only after moving or restoring a service's directories; `SERVICE:start`
   does not repeat it, since checking a large tree like Plex's metadata on
   every start is slow.

4. **Start:** `task SERVICE:start`. `task --list` shows every task.

5. **If `MEDIA_ROOT` is a network share,** mount it from `/etc/fstab` and run
   `task docker:require-media` once. Docker then waits for the share at boot.
   Otherwise, if the share is unreachable, the containers start with the empty
   directory underneath and the apps treat the library as deleted. Start and
   restart tasks refuse to run while it is missing; after mounting it late,
   `task restart` restarts everything.

Without Task, export the variables first (`set -a; source .env.local; set +a`),
then run `./init.sh` once and `docker compose up -d` in the service's
directory under `services/`.

## Backups

The backup covers what would have to be put back by hand: the state each
application built up under `APPDATA_ROOT` (settings, indexers, quality profiles,
watch history, requests) and `.env.local`, which is gitignored and therefore
usually exists nowhere else. Anything a service fetches or rebuilds by itself,
such as artwork, caches and logs, is left out; see `scripts/backup-excludes.txt`.

Media is not included. Add libraries that cannot be downloaded again with
`BACKUP_EXTRA_PATHS`. A copy on the device already holding them protects
against deletion, but not against losing that device.

[restic](https://restic.net/) does the work, so snapshots are encrypted and
deduplicated. `RESTIC_REPOSITORY` can be a local disk, a NAS mount, SFTP, object
storage or an rclone remote.

Most applications keep their state in SQLite, and copying a database while it is
being written can produce a snapshot that restores corrupt. The backup therefore
stops every container using `APPDATA_ROOT`, also those not managed here, and
starts them again afterwards, even if the backup fails.

1. **Set up:**
   * Install restic.
   * Write a strong password to a file outside the repository and `chmod 600`
     it. Keep a copy elsewhere: without it, the backup cannot be opened.
   * Set `RESTIC_REPOSITORY` and `RESTIC_PASSWORD_FILE` in `.env.local`.
   * Create the repository once: `task backup:init`.

2. **Run it:**

   ```bash
   task backup             # stop, snapshot, restart, prune
   task backup:snapshots   # list what exists
   task backup:check       # verify repository integrity
   ```

3. **Schedule it:** `task backup:install` runs it nightly at 04:00 as the current
   user. `systemctl status homelab-backup.service` shows how the last run went.

Restore a snapshot into a scratch directory with
`task backup:restore -- latest /tmp/restore`. Do this once before you need it,
an untested backup is only a hypothesis.
