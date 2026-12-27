# Zabbix 7.4 Podman Quadlet Stack (AlmaLinux 10)

Rootful Podman Quadlet deployment for Zabbix 7.4 (PostgreSQL 16, Zabbix Server, and Nginx web frontend) based on [setup-notes.md](setup-notes.md).

## Files

- `quadlets/zabbix.network` — Isolated Podman bridge network (`zabbix-net`)
- `quadlets/zabbix-postgres.container` — PostgreSQL 16 (`postgres:16-alpine`), 2G memory limit, `/opt/zabbix/pgdata` with `:Z` SELinux label
- `quadlets/zabbix-server.container` — Zabbix Server (`zabbix-server-pgsql:alpine-7.4-latest`), port `10051`, 1G memory limit
- `quadlets/zabbix-web.container` — Zabbix Web Frontend (`zabbix-web-nginx-pgsql:alpine-7.4-latest`), port `8080`, 512M memory limit
- `zabbix.env.example` — Template for `/opt/zabbix/zabbix.env`
- `install.sh` — Installs directories, env file, Quadlet units, reloads systemd, starts the stack, and opens `firewalld` ports
- `install-agent2.sh` — Installs `zabbix-agent2` on AlmaLinux, Oracle Linux, or Ubuntu and points it to `zabbix01.iqpc.local`
- `uninstall.sh` — Stops services, removes Quadlet units, removes `firewalld` rules (preserves `/opt/zabbix` unless `--purge` is passed)

## Quick Start

Copy this repository to your AlmaLinux 10 host, then run:

```bash
chmod +x install.sh uninstall.sh
sudo ./install.sh
```

By default, `install.sh`:
1. Creates `/opt/zabbix/pgdata` with `chmod 700 /opt/zabbix`.
2. Creates `/opt/zabbix/zabbix.env` (`chmod 600`) with a randomly generated `POSTGRES_PASSWORD` (or uses the `POSTGRES_PASSWORD` environment variable if set). If `/opt/zabbix/zabbix.env` already exists, it is left untouched.
3. Installs the four Quadlet files into `/etc/containers/systemd/`.
4. Runs `systemctl daemon-reload` and `systemctl start zabbix-web.service` (which pulls in `zabbix-server` and `zabbix-postgres`).
5. Opens `8080/tcp` and `10051/tcp` in `firewalld` if active.

## First Login

Open `http://<your-server-ip>:8080` in your browser and sign in with:
- **Username:** `Admin`
- **Password:** `zabbix`

Change the default password immediately under **Users → Users → Admin**.

## Install Zabbix Agent 2 on Hosts

To install `zabbix-agent2` (7.4) on AlmaLinux, Oracle Linux, or Ubuntu and point it to `zabbix01.iqpc.local`:

```bash
chmod +x install-agent2.sh
sudo ./install-agent2.sh
```

Override defaults with flags if needed (run `./install-agent2.sh --help` for all options):

```bash
sudo ./install-agent2.sh --server zabbix01.iqpc.local --hostname my-host.iqpc.local
```

## Uninstall

To stop the stack and remove the Quadlet units while keeping database data and config:

```bash
sudo ./uninstall.sh
```

To also delete `/opt/zabbix` (PostgreSQL data and `zabbix.env`):

```bash
sudo ./uninstall.sh --purge
```
