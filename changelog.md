# Changelog

All notable changes to this project are documented in this file.

## [0.2.0] - 2026-12-26

### Added
- `install-agent2.sh` — Multi-distro installer for `zabbix-agent2` (7.4 by default) supporting:
  - **AlmaLinux** (`release/alma/<major>/...`) via `dnf`/`yum`
  - **Oracle Linux** (`release/oracle/<major>/...`) via `dnf`/`yum`
  - **Ubuntu** (`release/ubuntu/pool/main/z/zabbix-release/...`) via `dpkg` + `apt-get`
- Configures `Server`, `ServerActive`, and `Hostname` in `/etc/zabbix/zabbix_agent2.conf` (defaulting to `zabbix01.iqpc.local`, backing up the original config to `.bak`).
- Opens port `10050/tcp` in `firewalld` or `ufw` if active (skippable with `--no-firewall`).
- Enables and restarts `zabbix-agent2`.
- Supports `--server`, `--hostname`, `--version`, `--no-firewall`, and `--help` flags.
- Excludes `zabbix*` from `/etc/yum.repos.d/epel.repo` on RHEL-family hosts if EPEL is present.
- Updated `README.md` with `install-agent2.sh` usage.

## [0.1.0] - 2026-12-26

Initial setup of the rootful Podman Quadlet stack for Zabbix 7.4 on AlmaLinux 10, based on `setup-notes.md`.

### Added
- **Podman Quadlet units** under `quadlets/`:
  - `quadlets/zabbix.network` — Defines the isolated `zabbix-net` bridge network for inter-container DNS resolution (`zabbix-postgres`, `zabbix-server`).
  - `quadlets/zabbix-postgres.container` — PostgreSQL 16 (`docker.io/library/postgres:16-alpine`), persistent volume `/opt/zabbix/pgdata:/var/lib/postgresql/data:Z` (SELinux relabeling), `2G` memory limit, `Restart=always`, `TimeoutStartSec=120`.
  - `quadlets/zabbix-server.container` — Zabbix Server (`docker.io/zabbix/zabbix-server-pgsql:alpine-7.4-latest`), depends on `zabbix-postgres.service`, publishes `10051:10051`, `1G` memory limit, `Restart=always`, `TimeoutStartSec=120`.
  - `quadlets/zabbix-web.container` — Zabbix Web Frontend (`docker.io/zabbix/zabbix-web-nginx-pgsql:alpine-7.4-latest`), depends on `zabbix-server.service`, publishes `8080:8080`, `512M` memory limit, `Restart=always`, `TimeoutStartSec=120`.
- **Environment template**:
  - `zabbix.env.example` — Template for `/opt/zabbix/zabbix.env` with `POSTGRES_DB=zabbix`, `POSTGRES_USER=zabbix`, `POSTGRES_PASSWORD=ChangeMeStrongPassword`, `DB_SERVER_HOST=zabbix-postgres`, `ZBX_SERVER_HOST=zabbix-server`, and `PHP_TZ=America/Chicago`.
- **Install and uninstall scripts**:
  - `install.sh` — Rootful idempotent installer that:
    - Verifies root privileges and presence of `podman`, `systemctl`, template, and Quadlet files.
    - Creates `/opt/zabbix/pgdata` and sets `chmod 700 /opt/zabbix`.
    - Creates `/opt/zabbix/zabbix.env` (`chmod 600`) from `zabbix.env.example` if absent, setting `POSTGRES_PASSWORD` from the environment variable if provided or generating a 24-character random password via `openssl` (leaves existing `zabbix.env` untouched).
    - Installs Quadlet files into `/etc/containers/systemd/` (`0644`).
    - Runs `systemctl daemon-reload` and starts `zabbix-web.service` (pulling in `zabbix-server` and `zabbix-postgres` via `Requires=`).
    - Opens `8080/tcp` and `10051/tcp` in `firewalld` and reloads if `firewall-cmd` is installed and `firewalld` is active.
    - Prints running containers, systemd unit status, and first-login instructions (`http://<your-server-ip>:8080`, default `Admin` / `zabbix`).
  - `uninstall.sh` — Rootful teardown script that stops Zabbix services, removes Quadlet units from `/etc/containers/systemd/`, reloads systemd, and removes `8080/tcp` and `10051/tcp` `firewalld` rules if active. Preserves `/opt/zabbix` unless `--purge` is passed.
- **Documentation & repo config**:
  - `README.md` — Overview, quick-start instructions, first-login note, and uninstall commands.
  - `.gitattributes` — Enforces LF line endings (`text eol=lf`) for `*.sh`, `*.container`, `*.network`, and `*.env.example`.

### Verification Notes
- Verified all generated files use LF line endings (no CRLF).
- `bash -n` syntax validation could not run inside the Windows sandbox (Git Bash failed to initialize with `0xC0000022`); run `bash -n install.sh uninstall.sh` on the AlmaLinux 10 host before executing `sudo ./install.sh`.
