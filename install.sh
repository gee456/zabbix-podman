#!/usr/bin/env bash
set -euo pipefail

# Rootful Podman Quadlet installer for Zabbix 7.4 on AlmaLinux 10

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZABBIX_DIR="/opt/zabbix"
PGDATA_DIR="${ZABBIX_DIR}/pgdata"
ENV_FILE="${ZABBIX_DIR}/zabbix.env"
ENV_TEMPLATE="${SCRIPT_DIR}/zabbix.env.example"
QUADLET_SRC_DIR="${SCRIPT_DIR}/quadlets"
QUADLET_DEST_DIR="/etc/containers/systemd"

QUADLET_FILES=(
    "zabbix.network"
    "zabbix-postgres.container"
    "zabbix-server.container"
    "zabbix-web.container"
)

if [[ "${EUID}" -ne 0 ]]; then
    echo "Error: This script must be run as root (e.g., sudo ./install.sh)." >&2
    exit 1
fi

for cmd in podman systemctl; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "Error: Required command '${cmd}' not found." >&2
        exit 1
    fi
done

if [[ ! -f "${ENV_TEMPLATE}" ]]; then
    echo "Error: Missing environment template: ${ENV_TEMPLATE}" >&2
    exit 1
fi

for file in "${QUADLET_FILES[@]}"; do
    if [[ ! -f "${QUADLET_SRC_DIR}/${file}" ]]; then
        echo "Error: Missing Quadlet file: ${QUADLET_SRC_DIR}/${file}" >&2
        exit 1
    fi
done

echo "==> Creating Zabbix directories..."
mkdir -p "${PGDATA_DIR}"
chmod 700 "${ZABBIX_DIR}"

if [[ -f "${ENV_FILE}" ]]; then
    echo "==> Existing ${ENV_FILE} found; leaving it unchanged."
else
    echo "==> Creating ${ENV_FILE} from template..."
    cp "${ENV_TEMPLATE}" "${ENV_FILE}"

    if [[ -n "${POSTGRES_PASSWORD:-}" ]]; then
        DB_PASS="${POSTGRES_PASSWORD}"
    elif command -v openssl >/dev/null 2>&1; then
        DB_PASS="$(openssl rand -base64 32 | tr -d '=+/' | cut -c1-24)"
    else
        DB_PASS=""
    fi

    if [[ -n "${DB_PASS}" ]]; then
        sed -i "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=${DB_PASS}|" "${ENV_FILE}"
        echo "==> Generated and saved a random POSTGRES_PASSWORD in ${ENV_FILE}."
    else
        echo "WARNING: Could not auto-generate a password (openssl not found)."
        echo "         Edit ${ENV_FILE} and replace ChangeMeStrongPassword before using in production."
    fi
fi
chmod 600 "${ENV_FILE}"

echo "==> Installing Quadlet unit files to ${QUADLET_DEST_DIR}..."
mkdir -p "${QUADLET_DEST_DIR}"
for file in "${QUADLET_FILES[@]}"; do
    install -m 0644 "${QUADLET_SRC_DIR}/${file}" "${QUADLET_DEST_DIR}/${file}"
done

echo "==> Reloading systemd daemon..."
systemctl daemon-reload

echo "==> Starting Zabbix stack (first run may take 1-2 minutes to pull images and initialize the database)..."
systemctl start zabbix-web.service

if command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    echo "==> Opening firewalld ports 8080/tcp and 10051/tcp..."
    firewall-cmd --permanent --add-port=8080/tcp
    firewall-cmd --permanent --add-port=10051/tcp
    firewall-cmd --reload
else
    echo "==> Skipping firewalld configuration (firewall-cmd not found or firewalld inactive)."
fi

echo
echo "==> Running containers:"
podman ps --filter "name=zabbix-"

echo
echo "==> Service status:"
systemctl --no-pager --lines=5 status zabbix-postgres.service zabbix-server.service zabbix-web.service || true

echo
echo "==> Zabbix 7.4 installation complete!"
echo "    Web UI:           http://<your-server-ip>:8080"
echo "    Default login:    Admin / zabbix  (change immediately under Users -> Users -> Admin)"
echo "    Environment file: ${ENV_FILE}"
