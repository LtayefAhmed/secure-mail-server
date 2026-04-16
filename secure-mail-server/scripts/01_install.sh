#!/bin/bash
###############################################################################
# PHASE 01: Package Installation & Repository Setup
###############################################################################
set -euo pipefail

# ── LOAD ENVIRONMENT VARIABLES (from deploy.sh exports) ─────────────────
HOSTNAME_FQDN="${HOSTNAME_FQDN:-mail.local}"
STATIC_IP="${STATIC_IP:-192.168.1.100}"
GATEWAY="${GATEWAY:-192.168.1.1}"
DNS1="${DNS1:-8.8.8.8}"
DNS2="${DNS2:-8.8.4.4}"

echo "[01] Setting hostname..."
hostnamectl set-hostname "${HOSTNAME_FQDN}"

# Add hosts entry only if not already present
if ! grep -q "${HOSTNAME_FQDN}" /etc/hosts; then
    echo "${STATIC_IP}  ${HOSTNAME_FQDN}  mail" >> /etc/hosts
fi

echo "[01] Configuring static IP via NetworkManager..."
CONN_NAME=$(nmcli -t -f NAME con show --active | head -1)
if [[ -n "${CONN_NAME}" ]]; then
    nmcli con mod "${CONN_NAME}" ipv4.addresses "${STATIC_IP}/24"
    nmcli con mod "${CONN_NAME}" ipv4.gateway "${GATEWAY}"
    nmcli con mod "${CONN_NAME}" ipv4.dns "${DNS1} ${DNS2}"
    nmcli con mod "${CONN_NAME}" ipv4.method manual
    nmcli con mod "${CONN_NAME}" connection.autoconnect yes
    echo "[01] Static IP configured on connection: ${CONN_NAME}"
    echo "[01] NOTE: Network changes will apply on next reboot or 'nmcli con up ${CONN_NAME}'"
else
    echo "[01] WARNING: No active network connection found. Configure manually."
fi

echo "[01] Updating system packages..."
dnf update -y --quiet

echo "[01] Installing EPEL repository..."
dnf install -y epel-release
dnf config-manager --set-enabled crb 2>/dev/null || dnf config-manager --set-enabled powertools 2>/dev/null || true

echo "[01] Installing core packages..."
dnf install -y \
    postfix postfix-pcre \
    dovecot \
    httpd \
    mod_ssl \
    mariadb-server mariadb \
    php php-mysqlnd php-gd php-mbstring php-intl php-xml php-json php-zip php-ldap php-pear php-curl php-pdo php-opcache \
    certbot \
    fail2ban fail2ban-firewalld \
    google-authenticator qrencode \
    firewalld \
    policycoreutils-python-utils \
    setools-console \
    tar wget curl git unzip \
    rsyslog logrotate \
    bind-utils net-tools nmap-ncat \
    pam-devel \
    cronie \
    mailx \
    cyrus-sasl cyrus-sasl-plain cyrus-sasl-lib

echo "[01] Installing Roundcube from EPEL..."
dnf --enablerepo=epel -y install roundcubemail php-mysqlnd || {
    echo "[01] Roundcube not in EPEL, will install from source in phase 04."
    touch /tmp/.roundcube_from_source
}

echo "[01] Installing additional PHP modules for Roundcube..."
dnf install -y php-pspell php-enchant || true

echo "[01] Verifying critical packages..."
for pkg in postfix dovecot httpd mariadb-server php fail2ban google-authenticator firewalld; do
    if rpm -q "$pkg" &>/dev/null; then
        echo "  ✓ ${pkg} installed"
    else
        echo "  ✗ ${pkg} MISSING - attempting reinstall"
        dnf install -y "$pkg"
    fi
done

echo "[01] Phase 01 complete: All packages installed."
