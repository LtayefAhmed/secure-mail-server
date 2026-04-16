#!/bin/bash
###############################################################################
# SECURE MAIL SERVER - MASTER DEPLOYMENT SCRIPT
# Target: Rocky Linux 10 | VMware Workstation Pro
# Author: Infrastructure Engineering Team
# Usage:  sudo bash deploy.sh
###############################################################################
set -euo pipefail

export PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export LOG_DIR="/var/log/mailserver-deploy"
export LOG_FILE="${LOG_DIR}/deploy-$(date +%Y%m%d-%H%M%S).log"
export DOMAIN="mail.local"
export HOSTNAME_FQDN="mail.local"
export MAIL_DOMAIN="mail.local"
export STATIC_IP="192.168.1.100"
export GATEWAY="192.168.1.1"
export DNS1="8.8.8.8"
export DNS2="8.8.4.4"
export DEMO_USER="mailuser"
export DEMO_PASS="SecureMail@2026"
export DB_ROOT_PASS="MariaDB@Root2026"
export DB_RC_USER="roundcube"
export DB_RC_PASS="RoundCube@DB2026"
export SSL_DIR="/etc/pki/tls/mailserver"
export RC_VERSION="1.6.9"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

mkdir -p "${LOG_DIR}"

log() {
    local level="$1"; shift
    local msg="$*"
    local ts
    ts=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${ts}] [${level}] ${msg}" | tee -a "${LOG_FILE}"
}

banner() {
    echo -e "${CYAN}"
    cat << 'EOF'
  ╔═══════════════════════════════════════════════════════════════╗
  ║         SECURE LINUX MAIL SERVER DEPLOYMENT                  ║
  ║         Rocky Linux 10 | Postfix + Dovecot + Roundcube      ║
  ║         Multi-Factor Authentication Enabled                  ║
  ╚═══════════════════════════════════════════════════════════════╝
EOF
    echo -e "${NC}"
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        echo -e "${RED}[FATAL] This script must be run as root.${NC}"
        exit 1
    fi
}

check_os() {
    if ! grep -q "Rocky Linux" /etc/os-release 2>/dev/null; then
        echo -e "${YELLOW}[WARN] This script is designed for Rocky Linux 10. Proceeding anyway...${NC}"
    fi
    log "INFO" "OS: $(cat /etc/os-release | grep PRETTY_NAME | cut -d= -f2)"
}

run_phase() {
    local phase_num="$1"
    local phase_name="$2"
    local script="$3"
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${GREEN}  [PHASE ${phase_num}/10] ${phase_name}${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    log "INFO" "Starting Phase ${phase_num}: ${phase_name}"

    if [[ -f "${PROJECT_DIR}/scripts/${script}" ]]; then
        bash "${PROJECT_DIR}/scripts/${script}" 2>&1 | tee -a "${LOG_FILE}"
        if [[ ${PIPESTATUS[0]} -eq 0 ]]; then
            echo -e "${GREEN}  ✓ Phase ${phase_num} completed successfully${NC}"
            log "INFO" "Phase ${phase_num} completed successfully"
        else
            echo -e "${RED}  ✗ Phase ${phase_num} failed. Check ${LOG_FILE}${NC}"
            log "ERROR" "Phase ${phase_num} FAILED"
            exit 1
        fi
    else
        echo -e "${RED}  ✗ Script not found: ${script}${NC}"
        exit 1
    fi
}

main() {
    banner
    check_root
    check_os

    echo -e "${YELLOW}  Configuration Summary:${NC}"
    echo -e "    Domain:     ${DOMAIN}"
    echo -e "    Static IP:  ${STATIC_IP}"
    echo -e "    Demo User:  ${DEMO_USER}"
    echo -e "    SSL Dir:    ${SSL_DIR}"
    echo ""
    echo -e "${YELLOW}  Press ENTER to begin deployment or Ctrl+C to abort...${NC}"
    read -r

    local start_time
    start_time=$(date +%s)

    run_phase "01" "Prerequisites & Repository Setup"    "01_install.sh"
    run_phase "02" "SSL/TLS Certificate Generation"      "02_ssl_setup.sh"
    run_phase "03" "Postfix & Dovecot Configuration"     "03_configure_mail.sh"
    run_phase "04" "Roundcube Webmail Setup"              "04_setup_roundcube.sh"
    run_phase "05" "MFA / Google Authenticator Setup"     "05_setup_mfa.sh"
    run_phase "06" "Firewall Configuration"               "06_firewall_setup.sh"
    run_phase "07" "System Hardening & Fail2ban"          "07_system_hardening.sh"
    run_phase "08" "Demo User Creation"                   "08_create_demo_user.sh"
    run_phase "09" "Service Activation & Boot Config"     "09_start_services.sh"
    run_phase "10" "Deployment Verification"              "10_verify.sh"

    local end_time elapsed
    end_time=$(date +%s)
    elapsed=$((end_time - start_time))

    echo ""
    echo -e "${CYAN}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║              DEPLOYMENT COMPLETE                             ║${NC}"
    echo -e "${CYAN}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "${GREEN}  Deployment finished in ${elapsed} seconds.${NC}"
    echo -e ""
    echo -e "  ${BOLD}Access Points:${NC}"
    echo -e "    Webmail:    https://${STATIC_IP}/roundcubemail"
    echo -e "    Webmail:    https://${DOMAIN}/roundcubemail  (if DNS/hosts configured)"
    echo -e "    IMAPS:      ${STATIC_IP}:993"
    echo -e "    SMTPS:      ${STATIC_IP}:465"
    echo -e "    SMTP Sub:   ${STATIC_IP}:587"
    echo -e "    SSH:        ${STATIC_IP}:22"
    echo -e ""
    echo -e "  ${BOLD}Demo Credentials:${NC}"
    echo -e "    User:       ${DEMO_USER}"
    echo -e "    Password:   ${DEMO_PASS}"
    echo -e ""
    echo -e "  ${BOLD}MFA Setup Required:${NC}"
    echo -e "    SSH into the server as ${DEMO_USER} and run:"
    echo -e "      google-authenticator -t -d -f -r 3 -R 30 -w 3"
    echo -e "    Then scan the QR code with Google Authenticator app."
    echo -e ""
    echo -e "  ${BOLD}Roundcube 2FA:${NC}"
    echo -e "    Login to Roundcube → Settings → 2-Factor Authentication"
    echo -e "    Enable and scan QR code."
    echo -e ""
    echo -e "  ${BOLD}Log File:${NC} ${LOG_FILE}"
    echo -e ""
    echo -e "  ${BOLD}Client hosts file entry (on your workstation):${NC}"
    echo -e "    ${STATIC_IP}  mail.local"
    echo ""
}

main "$@"
