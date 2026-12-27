Here are the ready-to-use Podman Quadlet unit files for a rootful Zabbix 7.4 stack (PostgreSQL, Zabbix Server, and Nginx frontend) on AlmaLinux 10.
Using rootful Quadlets in /etc/containers/systemd/ simplifies binding standard ports, managing SELinux volume labels (:Z), and integrating with firewalld.

1. Create Directories and Environment File

First, create the persistent storage directory for PostgreSQL and a shared environment file to hold your database credentials securely.
bash
mkdir -p /opt/zabbix/pgdata
chmod 700 /opt/zabbix
Use code with caution.
Create /opt/zabbix/zabbix.env and replace ChangeMeStrongPassword with a secure password:
ini
# /opt/zabbix/zabbix.env
POSTGRES_DB=zabbix
POSTGRES_USER=zabbix
POSTGRES_PASSWORD=ChangeMeStrongPassword
DB_SERVER_HOST=zabbix-postgres
ZBX_SERVER_HOST=zabbix-server
PHP_TZ=America/Chicago
Use code with caution.
Lock down the file permissions so only root can read the password:
bash
chmod 600 /opt/zabbix/zabbix.env
Use code with caution.

2. Create the Podman Quadlet Files

Place all four files below inside /etc/containers/systemd/. Podman's systemd generator automatically translates these into native systemd services.

A. Network Definition: /etc/containers/systemd/zabbix.network

Creates an isolated bridge network so the containers can resolve each other by name (zabbix-postgres and zabbix-server).
ini
[Unit]
Description=Zabbix Isolated Podman Network

[Network]
NetworkName=zabbix-net
Use code with caution.

B. PostgreSQL Database: /etc/containers/systemd/zabbix-postgres.container

Runs PostgreSQL 16 with the :Z SELinux flag so the container can write to /opt/zabbix/pgdata, plus a 2G memory cap.
ini
[Unit]
Description=Zabbix PostgreSQL Database
After=network-online.target

[Container]
Image=docker.io/library/postgres:16-alpine
ContainerName=zabbix-postgres
Network=zabbix.network
EnvironmentFile=/opt/zabbix/zabbix.env
Volume=/opt/zabbix/pgdata:/var/lib/postgresql/data:Z
Memory=2G

[Service]
Restart=always
TimeoutStartSec=120

[Install]
WantedBy=multi-user.target
Use code with caution.

C. Zabbix Server: /etc/containers/systemd/zabbix-server.container

Starts after PostgreSQL, exposes port 10051 for incoming Zabbix agents, and enforces a 1G memory limit.
ini
[Unit]
Description=Zabbix Server (PostgreSQL)
After=zabbix-postgres.service
Requires=zabbix-postgres.service

[Container]
Image=docker.io/zabbix/zabbix-server-pgsql:alpine-7.4-latest
ContainerName=zabbix-server
Network=zabbix.network
EnvironmentFile=/opt/zabbix/zabbix.env
PublishPort=10051:10051
Memory=1G

[Service]
Restart=always
TimeoutStartSec=120

[Install]
WantedBy=multi-user.target
Use code with caution.

D. Zabbix Web Frontend: /etc/containers/systemd/zabbix-web.container

Starts after Zabbix Server, exposes the Nginx web UI on port 8080, and caps RAM at 512M.
ini
[Unit]
Description=Zabbix Web Frontend (Nginx + PostgreSQL)
After=zabbix-server.service
Requires=zabbix-server.service

[Container]
Image=docker.io/zabbix/zabbix-web-nginx-pgsql:alpine-7.4-latest
ContainerName=zabbix-web
Network=zabbix.network
EnvironmentFile=/opt/zabbix/zabbix.env
PublishPort=8080:8080
Memory=512M

[Service]
Restart=always
TimeoutStartSec=120

[Install]
WantedBy=multi-user.target
Use code with caution.

3. Start Services and Open Firewall

1. Reload systemd to generate the Quadlet services (you do not run systemctl enable on Quadlet files—WantedBy=multi-user.target inside the .container file handles boot persistence automatically):bash
systemctl daemon-reload
Use code with caution.
2. Start the stack (starting zabbix-web automatically pulls in zabbix-server and zabbix-postgres via the Requires= directives):bash
systemctl start zabbix-web.service
Use code with caution.
(Note: The first start will take a minute or two while Podman pulls the images and Zabbix initializes the PostgreSQL schema.)
3. Verify everything is running:bash
podman ps
systemctl status zabbix-postgres zabbix-server zabbix-web
Use code with caution.
4. Open firewalld ports for the web interface (8080) and active agents/trappers (10051):bash
firewall-cmd --permanent --add-port=8080/tcp
firewall-cmd --permanent --add-port=10051/tcp
firewall-cmd --reload
Use code with caution.
5. Log in: Open http://<your-server-ip>:8080 in your browser and sign in with username Admin and password zabbix (change this immediately under Users -> Users -> Admin).
If you'd like to expand or customize this setup, let me know:
• If you want to place Nginx or HAProxy in front of port 8080 with HTTPS/TLS certificates
• If you want to add a Zabbix Agent 2 container (or native RPM agent) to monitor the AlmaLinux 10 host itself
• If you'd prefer rootless Quadlets under a dedicated unprivileged user instead of rootful units
