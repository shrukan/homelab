# homelab

This repository contains the configuration files and scripts for my homelab setup,
consisting of various containers.

## Contents

* `services/`: All service related files such as compose and initialization script.
* `scripts/`: Maintenance scripts and the systemd units that schedule them.
* `docs/genres-and-tags.md`: Which genres and tags to use in Audiobookshelf and
  Komga.
* `.github/dependabot.yml`: Proposes a pull request when a newer image version is
  published. A new service directory has to be added to its list, and to the
  `includes` in `Taskfile.yml`.

## Services

Following services are available

* Audiobookshelf: (Audio-)book management.
* Komga: Comic and manga library, with Komf fetching the metadata.
* Sabnzbd: NZB downloader.
* Arr-Stack: Multiple Arr apps for tv-show and movie management.
* Plex: Tool for watching movies and TV shows.
* Uptime Kuma: Monitors the other services and the nightly backup, and sends a
  notification when one of them fails.
* Homepage: Dashboard linking every service, with live figures from each.
* Profilarr: Quality profiles and custom formats, synced to Sonarr and Radarr.
* Beszel: CPU, memory, disk and network of the host and every container, with
  history and alerts.
* ReadMeABook: Audiobook requests, downloaded with SABnzbd into Audiobookshelf.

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

## Comics

Komga reads `Library/Comics` and `Library/Mangas` under `MEDIA_ROOT`, seen in
the container as `/comics` and `/mangas`. Every folder that contains files is
one series, so all volumes of a series belong directly into the same folder:
`Comics/Series/Series 01 (Title).cbz`, not in a folder per volume. Western
comics go into `Comics`, manga, manhwa and webtoons into `Mangas`, since Komf
uses different metadata sources for them.

Name the files so that Komf recognizes the number:

| Type | Name |
| --- | --- |
| Manga volume | `Series v01.cbz` |
| Manga chapter | `Series c001.cbz` |
| Comic | `Series 01 (Title).cbz` |

Leading zeros keep the order right. In a comic's name, only parentheses may
follow the number: Komf ignores it in `Series 01 - Title.cbz`.

1. **Start it:** `task komga:init`, then `task komga:start`. Create the admin
   account at `http://HOMELAB_HOST:25600` (`KOMGA_PORT`) and add a library for
   `/comics` and one for `/mangas`.
2. **Metadata:** set `KOMGA_USER`, `KOMGA_PASSWORD` and `COMICVINE_API_KEY` in
   `.env.local`, enable `comicVine` in
   `APPDATA_ROOT/komf/config/application.yml`, and run `task komga:start` and
   `task komga:restart`. Komf then handles every series that is added. Set
   genres and tags by hand, see [Genres and tags](docs/genres-and-tags.md).
3. **Wrong match:** append the ComicVine volume to the folder name, e.g.
   `Series [cv-12345]`, with the number from the volume's address
   (`4050-12345`). This needs `comicVineIdFormat`, which `init.sh` sets in a
   new `application.yml`.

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

4. **Get notified:** with `BACKUP_PUSH_URL` set, every run reports to Uptime
   Kuma, see *Monitoring*.

Restore a snapshot into a scratch directory with
`task backup:restore -- latest /tmp/restore`. Do this once before you need it,
an untested backup is only a hypothesis.

## Monitoring

Uptime Kuma checks the services and notifies you when one stops answering or
the nightly backup fails. It does not need the media share, so its start and
restart tasks skip that check: it keeps running to report the missing share.

1. **Start it:** `task uptime-kuma:init`, then `task uptime-kuma:start`, and
   create the admin account at `http://HOST:3001` (`UPTIME_KUMA_PORT`).

2. **Notifications:** Settings → Notifications, e.g. ntfy, Telegram, Discord or
   email. Tick *Default enabled* so every new monitor uses it.

3. **One HTTP monitor per service.** The other services run in their own
   compose projects, so use their published ports on the host, reached from the
   container as `host.docker.internal`:

   | Service | URL |
   | --- | --- |
   | Sonarr | `http://host.docker.internal:8989/ping` |
   | Radarr | `http://host.docker.internal:7878/ping` |
   | Radarr 4K | `http://host.docker.internal:7879/ping` |
   | Prowlarr | `http://host.docker.internal:9696/ping` |
   | Seerr | `http://host.docker.internal:5055` |
   | Tautulli | `http://host.docker.internal:8181` |
   | SABnzbd | `http://172.17.0.1:8080` (see below) |
   | Plex | `http://host.docker.internal:32400/identity` |
   | Audiobookshelf | `http://host.docker.internal:13378/healthcheck` |
   | Komga | `http://host.docker.internal:25600/actuator/health` |

   SABnzbd refuses unknown host names ("Hostname verification failed") but
   accepts IP addresses, so it gets the IP `host.docker.internal` stands for
   (`docker exec uptime-kuma getent hosts host.docker.internal`, usually
   `172.17.0.1`). Alternatively add `host.docker.internal` to SABnzbd's
   `host_whitelist` (Config → Special). Seerr and Tautulli redirect to their
   login page, which counts as up.

   Adjust the ports if `.env.local` changes them. Give each monitor a few
   retries: the nightly backup stops the containers for a few minutes.

4. **The backup:** add a monitor of type *Push* with a heartbeat interval of
   25 hours (90000 seconds), and put its URL, without the query part, into
   `BACKUP_PUSH_URL` in `.env.local`. Each run then reports up, or down with
   the reason; a run that never happens is reported when the interval passes.

Docker itself waits for the media share at boot when `task docker:require-media`
was run. Until the share is there, Uptime Kuma does not run either, so it
cannot report that case.

## Dashboard

Homepage shows every service as a tile with a link and live figures, at
`http://HOMELAB_HOST:3000` (`HOMEPAGE_PORT`).

Its configuration is in `services/homepage/config/` and mounted read-only:
change it here, not in the container. The services are not listed there.
Each one declares its tile with `homepage.*` labels in its own `compose.yml`,
so a new service appears with its compose file and a removed one disappears.
Homepage reads the labels, and whether the containers run, through a socket
proxy that only allows reading container information, not the Docker socket
itself.

1. **Set `HOMELAB_HOST`** in `.env.local` to the address you open the dashboard
   at, e.g. the host's IP. Homepage refuses requests for other host names, and
   the tiles link there.
2. **Add the API keys** of the widgets you want (see `.env.example`). The keys
   reach Homepage as `HOMEPAGE_VAR_*` variables and are referenced in the
   labels, so none of them is in a compose file. A widget without its key
   shows an error; its tile and link still work.
3. **Start it:** `task homepage:start`. A service's tile appears once its
   container was created with the labels, so after adding or changing labels
   run `task SERVICE:start` for that service (which recreates the container).

