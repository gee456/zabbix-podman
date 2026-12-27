#!/usr/bin/env bash
set -euo pipefail

# Installs Zabbix Agent 2 (7.4 by default) and points it to zabbix01.iqpc.local
# Supported OSes: AlmaLinux, Oracle Linux, Ubuntu

ZABBIX_SERVER="${ZABBIX_SERVER:-zabbix01.iqpc.local}"
ZABBIX_VERSION="${ZABBIX_VERSION:-7.4}"
AGENT_HOSTNAME="${AGENT_HOSTNAME:-$(hostname -f 2>/dev/null || hostname)}"
OPEN_FIREWALL=1

usage() {
    cat <<EOF
Usage: sudo $0 [options]

Options:
  -s, --server HOST     Zabbix server address (default: ${ZABBIX_SERVER})
  -H, --hostname NAME   Agent Hostname value (default: ${AGENT_HOSTNAME})
  -v, --version VER     Zabbix release version (default: ${ZABBIX_VERSION})
      --no-firewall     Skip opening port 10050/tcp in firewalld/ufw
  -h, --help            Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -s|--server)
            ZABBIX_SERVER="$2"
            shift 2
            ;;
        -H|--hostname)
            AGENT_HOSTNAME="$2"
            shift 2
            ;;
        -v|--version)
            ZABBIX_VERSION="$2"
            shift 2
            ;;
        --no-firewall)
            OPEN_FIREWALL=0
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ "${EUID}" -ne 0 ]]; then
    echo "Error: This script must be run as root (e.g., sudo $0)." >&2
    exit 1
fi

if [[ ! -r /etc/os-release ]]; then
    echo "Error: Cannot read /etc/os-release to detect operating system." >&2
    exit 1
fi

# shellcheck disable=SC1091
source /etc/os-release

OS_ID="${ID:-unknown}"
OS_VERSION="${VERSION_ID:-}"
MAJOR_VER="${OS_VERSION%%.*}"

echo "==> Detected OS: ${PRETTY_NAME:-${OS_ID} ${OS_VERSION}}"
echo "==> Configuring Zabbix Agent 2 (${ZABBIX_VERSION}) -> ${ZABBIX_SERVER} (Hostname=${AGENT_HOSTNAME})"

install_rhel_family() {
    local repo_distro="$1"
    local repo_url="https://repo.zabbix.com/zabbix/${ZABBIX_VERSION}/release/${repo_distro}/${MAJOR_VER}/noarch/zabbix-release-latest-${ZABBIX_VERSION}.el${MAJOR_VER}.noarch.rpm"
    local pkg_mgr="dnf"

    if ! command -v dnf >/dev/null 2>&1; then
        pkg_mgr="yum"
    fi

    echo "==> Installing Zabbix repository package: ${repo_url}"
    rpm -Uvh --replacepkgs "${repo_url}"

    # Exclude zabbix packages from EPEL if EPEL repo exists
    if [[ -f /etc/yum.repos.d/epel.repo ]] && ! grep -q '^excludepkgs=.*zabbix' /etc/yum.repos.d/epel.repo; then
        echo "==> Excluding zabbix* packages from EPEL repo..."
        sed -i '/^\[epel\]/a excludepkgs=zabbix*' /etc/yum.repos.d/epel.repo
    fi

    echo "==> Installing zabbix-agent2 via ${pkg_mgr}..."
    "${pkg_mgr}" clean all
    "${pkg_mgr}" install -y zabbix-agent2
}

install_ubuntu() {
    local deb_file
    local deb_url="https://repo.zabbix.com/zabbix/${ZABBIX_VERSION}/release/ubuntu/pool/main/z/zabbix-release/zabbix-release_latest_${ZABBIX_VERSION}+ubuntu${OS_VERSION}_all.deb"

    deb_file="$(mktemp /tmp/zabbix-release.XXXXXX.deb)"
    trap 'rm -f "${deb_file}"' EXIT

    echo "==> Downloading Zabbix repository package: ${deb_url}"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL -o "${deb_file}" "${deb_url}"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "${deb_file}" "${deb_url}"
    else
        echo "Error: Neither curl nor wget is available to download ${deb_url}." >&2
        exit 1
    fi

    echo "==> Installing Zabbix repository package..."
    dpkg -i "${deb_file}"

    echo "==> Updating apt cache and installing zabbix-agent2..."
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y zabbix-agent2
}

case "${OS_ID}" in
    almalinux)
        install_rhel_family "alma"
        ;;
    ol)
        install_rhel_family "oracle"
        ;;
    ubuntu)
        install_ubuntu
        ;;
    *)
        echo "Error: Unsupported OS '${OS_ID}'. Supported: almalinux, ol (Oracle Linux), ubuntu." >&2
        exit 1
        ;;
esac

CONF_FILE="/etc/zabbix/zabbix_agent2.conf"
if [[ ! -f "${CONF_FILE}" ]]; then
    echo "Error: Expected config file not found: ${CONF_FILE}" >&2
    exit 1
fi

if [[ ! -f "${CONF_FILE}.bak" ]]; then
    cp "${CONF_FILE}" "${CONF_FILE}.bak"
fi

echo "==> Updating ${CONF_FILE}..."
set_conf_value() {
    local key="$1"
    local value="$2"
    if grep -qE "^[#[:space:]]*${key}=" "${CONF_FILE}"; then
        sed -i "s|^[#[:space:]]*${key}=.*|${key}=${value}|" "${CONF_FILE}"
    else
        echo "${key}=${value}" >> "${CONF_FILE}"
    fi
}

set_conf_value "Server" "${ZABBIX_SERVER}"
set_conf_value "ServerActive" "${ZABBIX_SERVER}"
set_conf_value "Hostname" "${AGENT_HOSTNAME}"

if [[ "${OPEN_FIREWALL}" -eq 1 ]]; then
    if command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
        echo "==> Opening port 10050/tcp in firewalld..."
        firewall-cmd --permanent --add-port=10050/tcp
        firewall-cmd --reload
    elif command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
        echo "==> Opening port 10050/tcp in ufw..."
        ufw allow 10050/tcp
    else
        echo "==> No active firewalld/ufw detected; skipping port 10050/tcp rule."
    fi
fi

echo "==> Enabling and restarting zabbix-agent2..."
systemctl enable zabbix-agent2
systemctl restart zabbix-agent2

echo
echo "==> Service status:"
systemctl --no-pager --lines=5 status zabbix-agent2 || true

echo
echo "==> zabbix-agent2 installed and configured!"
echo "    Server / ServerActive: ${ZABBIX_SERVER}"
echo "    Hostname:              ${AGENT_HOSTNAME}"
echo "    Config file:           ${CONF_FILE}"
