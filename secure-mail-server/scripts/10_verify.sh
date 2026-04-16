#!/bin/bash
###############################################################################
# PHASE 10: Deployment Verification
###############################################################################
set -euo pipefail

# ── LOAD ENVIRONMENT VARIABLES ──────────────────────────────────────────
SSL_DIR="${SSL_DIR:-/etc/pki/tls/mailserver}"
DEMO_USER="${DEMO_USER:-mailuser}"

echo "[10] Running deployment verification..."
echo ""

PASS=0
FAIL=0
WARN=0

check() {
    local desc="$1"
    local cmd="$2"
    if eval "${cmd}" &>/dev/null; then
        echo -e "  \e[32m✓ PASS\e[0m  ${desc}"
        ((PASS++))
    else
        echo -e "  \e[31m✗ FAIL\e[0m  ${desc}"
        ((FAIL++))
    fi
}

warn_check() {
    local desc="$1"
    local cmd="$2"
    if eval "${cmd}" &>/dev/null; then
        echo -e "  \e[32m✓ PASS\e[0m  ${desc}"
        ((PASS++))
    else
        echo -e "  \e[33m⚠ WARN\e[0m  ${desc}"
        ((WARN++))
    fi
}

echo "── SERVICE STATUS ───────────────────────────────────────────────"
check "Postfix is running"    "systemctl is-active --quiet postfix"
check "Dovecot is running"    "systemctl is-active --quiet dovecot"
check "Apache HTTPD running"  "systemctl is-active --quiet httpd"
check "MariaDB is running"    "systemctl is-active --quiet mariadb"
check "Fail2ban is running"   "systemctl is-active --quiet fail2ban"
check "Firewalld is running"  "systemctl is-active --quiet firewalld"
check "SSHD is running"       "systemctl is-active --quiet sshd"

echo ""
echo "── PORT CONNECTIVITY ────────────────────────────────────────────"
check "SMTP (25) listening"        "ss -tlnp | grep -q ':25 '"
check "IMAP (143) listening"       "ss -tlnp | grep -q ':143 '"
check "HTTPS (443) listening"      "ss -tlnp | grep -q ':443 '"
check "SMTPS (465) listening"      "ss -tlnp | grep -q ':465 '"
check "Submission (587) listening" "ss -tlnp | grep -q ':587 '"
check "IMAPS (993) listening"      "ss -tlnp | grep -q ':993 '"
check "POP3S (995) listening"      "ss -tlnp | grep -q ':995 '"

echo ""
echo "── SSL CERTIFICATES ─────────────────────────────────────────────"
check "Server cert exists"    "test -f ${SSL_DIR}/server/server.crt"
check "Server key exists"     "test -f ${SSL_DIR}/server/server.key"
check "CA cert exists"        "test -f ${SSL_DIR}/ca/ca.crt"
check "DH params exist"       "test -f ${SSL_DIR}/server/dhparam.pem"
check "Cert chain valid"      "openssl verify -CAfile ${SSL_DIR}/ca/ca.crt ${SSL_DIR}/server/server.crt"

echo ""
echo "── CONFIGURATION FILES ──────────────────────────────────────────"
check "Postfix main.cf"       "test -f /etc/postfix/main.cf"
check "Postfix master.cf"     "test -f /etc/postfix/master.cf"
check "Dovecot config"        "test -f /etc/dovecot/dovecot.conf"
check "Dovecot SSL config"    "test -f /etc/dovecot/conf.d/10-ssl.conf"
check "Apache SSL vhost"      "test -f /etc/httpd/conf.d/ssl-mailserver.conf"
check "Roundcube config"      "test -f /etc/roundcubemail/config.inc.php || test -f /usr/share/roundcubemail/config/config.inc.php"
check "Fail2ban jail.local"   "test -f /etc/fail2ban/jail.local"

echo ""
echo "── MFA CONFIGURATION ────────────────────────────────────────────"
check "PAM sshd configured"        "grep -q 'pam_google_authenticator' /etc/pam.d/sshd"
check "SSH MFA config exists"      "test -f /etc/ssh/sshd_config.d/99-mfa-mailserver.conf"
check "Google Auth installed"      "which google-authenticator"
check "MFA helper script"          "test -x /usr/local/bin/setup-mfa.sh"
check "2FA plugin installed"       "test -d /usr/share/roundcubemail/plugins/twofactor_gauthenticator"

echo ""
echo "── USER & MAILDIR ───────────────────────────────────────────────"
check "Demo user exists"           "id ${DEMO_USER}"
check "Maildir exists"             "test -d /home/${DEMO_USER}/Maildir"
check "Welcome email delivered"    "ls /home/${DEMO_USER}/Maildir/new/ | grep -q welcome"
check "Google Auth config"         "test -f /home/${DEMO_USER}/.google_authenticator"

echo ""
echo "── SECURITY ─────────────────────────────────────────────────────"
check "Root SSH disabled"    "grep -q 'PermitRootLogin no' /etc/ssh/sshd_config.d/99-mfa-mailserver.conf"
check "Kernel hardening"     "test -f /etc/sysctl.d/99-mailserver-hardening.conf"
warn_check "SELinux enforcing"  "[[ \$(getenforce 2>/dev/null) == 'Enforcing' ]]"
check "Firewall active"      "firewall-cmd --state 2>/dev/null | grep -q running"

echo ""
echo "── SMTP DIALOG TEST ────────────────────────────────────────────"
SMTP_RESPONSE=$(echo "EHLO test" | timeout 5 nc -w3 127.0.0.1 25 2>/dev/null | head -1)
if echo "${SMTP_RESPONSE}" | grep -q "220"; then
    echo -e "  \e[32m✓ PASS\e[0m  SMTP banner: ${SMTP_RESPONSE}"
    ((PASS++))
else
    echo -e "  \e[31m✗ FAIL\e[0m  SMTP not responding"
    ((FAIL++))
fi

echo ""
echo "── HTTPS TEST ──────────────────────────────────────────────────"
HTTP_CODE=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1/ 2>/dev/null)
if [[ "${HTTP_CODE}" =~ ^(200|301|302|303)$ ]]; then
    echo -e "  \e[32m✓ PASS\e[0m  HTTPS responding (HTTP ${HTTP_CODE})"
    ((PASS++))
else
    echo -e "  \e[31m✗ FAIL\e[0m  HTTPS response: ${HTTP_CODE}"
    ((FAIL++))
fi

RC_CODE=$(curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1/roundcubemail/ 2>/dev/null)
if [[ "${RC_CODE}" =~ ^(200|301|302|303)$ ]]; then
    echo -e "  \e[32m✓ PASS\e[0m  Roundcube responding (HTTP ${RC_CODE})"
    ((PASS++))
else
    echo -e "  \e[31m✗ FAIL\e[0m  Roundcube response: ${RC_CODE}"
    ((FAIL++))
fi

echo ""
echo "── BOOT PERSISTENCE ────────────────────────────────────────────"
for svc in postfix dovecot httpd mariadb fail2ban firewalld; do
    check "${svc} enabled at boot" "systemctl is-enabled --quiet ${svc}"
done
check "Health check at boot" "systemctl is-enabled --quiet mailserver-ready.service"

# ── SUMMARY ──────────────────────────────────────────────────────────────
echo ""
echo "═══════════════════════════════════════════════════════════════"
TOTAL=$((PASS + FAIL + WARN))
echo -e "  Results: \e[32m${PASS} passed\e[0m / \e[31m${FAIL} failed\e[0m / \e[33m${WARN} warnings\e[0m / ${TOTAL} total"
echo "═══════════════════════════════════════════════════════════════"

if [[ ${FAIL} -eq 0 ]]; then
    echo -e "  \e[32m★ DEPLOYMENT SUCCESSFUL ★\e[0m"
else
    echo -e "  \e[31m✗ DEPLOYMENT HAS ISSUES - Review failures above\e[0m"
fi
echo ""

echo "[10] Phase 10 complete: Verification finished."
