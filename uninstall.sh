#!/usr/bin/env bash
set -euo pipefail

# Uninstall script for the rootful Podman Quadlet Zabbix 7.4 stack

ZABBIX_DIR="/opt/zabbix"
QUADLET_DEST_DIR="/etc/containers/systemd"
PURGE_DATA=0

for arg in "$@"; do
    case "${arg}" in
        --purge)
            PURGE_DATA=1
            ;;
        -h|--help)
            echo "Usage: $0 [--purge]"
            echo "  --purge   Also delete ${ZABBIX_DIR} (database data and zabbix.env)"
            exit 0
            ;;
        *)
            echo "Unknown option: ${arg}" >&2
            exit 1
            ;;
    esac
done

QUADLET_FILES=(
    "zabbix-web.container"
    "zabbix-server.container"
    "zabbix-postgres.container"
    "zabbix.network"
)

if [[ "${EUID}" -ne 0 ]]; then
    echo "Error: This script must be run as root (e.g., sudo ./uninstall.sh)." >&2
    exit 1
fi

echo "==> Stopping Zabbix services..."
systemctl stop zabbix-web.service zabbix-server.service zabbix-postgres.service 2>/dev/null || true

echo "==> Removing Quadlet files from ${QUADLET_DEST_DIR}..."
for file in "${QUADLET_FILES[@]}"; do
    rm -f "${QUADLET_DEST_DIR}/${file}"
done

echo "==> Reloading systemd daemon..."
systemctl daemon-reload

if command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    echo "==> Removing firewalld ports 8080/tcp and 10051/tcp..."
    firewall-cmd --permanent --remove-port=8080/tcp 2>/dev/null || true
    firewall-cmd --permanent --remove-port=10051/tcp 2>/dev/null || true
    firewall-cmd --reload
fi

if [[ "${PURGE_DATA}" -eq 1 ]]; then
    echo "==> Purging ${ZABBIX_DIR}..."
    rm -rf "${ZABBIX_DIR}"
else
    echo "==> Preserving ${ZABBIX_DIR} (pass --purge to delete database data and zabbix.env)."
fi

echo "==> Uninstall complete."
