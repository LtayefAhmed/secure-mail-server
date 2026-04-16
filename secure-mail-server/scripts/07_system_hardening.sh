#!/bin/bash
###############################################################################
# PHASE 07: System Hardening & Fail2ban
###############################################################################
set -euo pipefail

# ── LOAD ENVIRONMENT VARIABLES ──────────────────────────────────────────
SSL_DIR="${SSL_DIR:-/etc/pki/tls/mailserver}"

# ═══════════════════════════════════════════════════════════════════════════
# FAIL2BAN CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
echo "[07] Configuring Fail2ban..."

cat > /etc/fail2ban/jail.local << 'F2B_JAIL'
# ═══════════════════════════════════════════════════════════════════════════
# FAIL2BAN JAIL CONFIGURATION - Secure Mail Server
# ═══════════════════════════════════════════════════════════════════════════
[DEFAULT]
bantime    = 3600
findtime   = 600
maxretry   = 5
banaction  = firewallcmd-rich-rules[actiontype=<multiport>]
backend    = auto
usedns     = warn
destemail  = root@mail.local
sender     = fail2ban@mail.local
action     = %(action_mwl)s

# ── SSH ──────────────────────────────────────────────────────────────────
[sshd]
enabled  = true
port     = ssh
filter   = sshd
logpath  = /var/log/secure
maxretry = 3
bantime  = 7200

# ── POSTFIX ──────────────────────────────────────────────────────────────
[postfix]
enabled  = true
port     = smtp,465,submission
filter   = postfix[mode=more]
logpath  = /var/log/maillog
maxretry = 5
bantime  = 3600

[postfix-sasl]
enabled  = true
port     = smtp,465,submission
filter   = postfix[mode=auth]
logpath  = /var/log/maillog
maxretry = 3
bantime  = 7200

# ── DOVECOT ──────────────────────────────────────────────────────────────
[dovecot]
enabled  = true
port     = pop3,pop3s,imap,imaps
filter   = dovecot
logpath  = /var/log/dovecot.log
maxretry = 5
bantime  = 3600

# ── ROUNDCUBE ────────────────────────────────────────────────────────────
[roundcube-auth]
enabled  = true
port     = http,https
filter   = roundcube-auth
logpath  = /var/log/roundcubemail/errors.log
maxretry = 5
bantime  = 3600
F2B_JAIL

# ── ROUNDCUBE FILTER ─────────────────────────────────────────────────────
cat > /etc/fail2ban/filter.d/roundcube-auth.conf << 'F2B_RC'
# ═══════════════════════════════════════════════════════════════════════════
# Fail2ban filter for Roundcube authentication failures
# ═══════════════════════════════════════════════════════════════════════════
[Definition]
prefregex = ^.*IMAP Error.*$
failregex = ^.*IMAP Error: Login failed for .* from <HOST>\..*$
            ^.*Failed login for .* from <HOST>.*$
ignoreregex =
F2B_RC

# ── LOG FILES ────────────────────────────────────────────────────────────
# Create log files needed by fail2ban
touch /var/log/dovecot.log
chmod 644 /var/log/dovecot.log
mkdir -p /var/log/roundcubemail
touch /var/log/roundcubemail/errors.log
chown apache:apache /var/log/roundcubemail/errors.log
chmod 644 /var/log/roundcubemail/errors.log

echo "  ✓ Fail2ban configured"

# ═══════════════════════════════════════════════════════════════════════════
# KERNEL HARDENING
# ═══════════════════════════════════════════════════════════════════════════
echo "[07] Applying kernel hardening..."

cat > /etc/sysctl.d/99-mailserver-hardening.conf << 'SYSCTL'
# ═══════════════════════════════════════════════════════════════════════════
# KERNEL HARDENING - Secure Mail Server
# ═══════════════════════════════════════════════════════════════════════════

# ── NETWORK SECURITY ────────────────────────────────────────────────────
net.ipv4.ip_forward = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.secure_redirects = 0
net.ipv4.conf.default.secure_redirects = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.icmp_ignore_bogus_error_responses = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.tcp_syncookies = 1

# ── MEMORY SECURITY ─────────────────────────────────────────────────────
kernel.randomize_va_space = 2
kernel.dmesg_restrict = 1
kernel.kptr_restrict = 2

# ── FILE SYSTEM ──────────────────────────────────────────────────────────
fs.suid_dumpable = 0
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
SYSCTL

sysctl --system > /dev/null 2>&1
echo "  ✓ Kernel hardening applied"

# ═══════════════════════════════════════════════════════════════════════════
# SELINUX ENFORCEMENT
# ═══════════════════════════════════════════════════════════════════════════
echo "[07] Verifying SELinux status..."

if command -v getenforce &>/dev/null; then
    SELINUX_STATUS=$(getenforce)
    echo "  SELinux status: ${SELINUX_STATUS}"
    if [[ "${SELINUX_STATUS}" != "Enforcing" ]]; then
        echo "[07] Setting SELinux to enforcing..."
        setenforce 1 2>/dev/null || true
        sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config 2>/dev/null || true
    fi
fi

# ── SELINUX POSTFIX FIXES ───────────────────────────────────────────────
echo "[07] Applying SELinux policies for mail services..."
setsebool -P allow_postfix_local_write_mail_spool on 2>/dev/null || true

# ═══════════════════════════════════════════════════════════════════════════
# SECURE FILE PERMISSIONS
# ═══════════════════════════════════════════════════════════════════════════
echo "[07] Hardening file permissions..."

chmod 600 /etc/ssh/sshd_config
chmod 700 /etc/ssh/sshd_config.d
chmod 600 /etc/postfix/main.cf
chmod 644 /etc/dovecot/dovecot.conf
chmod 700 "${SSL_DIR}/server/server.key" 2>/dev/null || true
chmod 700 "${SSL_DIR}/ca/ca.key" 2>/dev/null || true

echo "  ✓ File permissions hardened"

# ═══════════════════════════════════════════════════════════════════════════
# LOGROTATE CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
echo "[07] Configuring log rotation..."

cat > /etc/logrotate.d/mailserver << 'LOGROTATE'
/var/log/dovecot.log
/var/log/dovecot-info.log
/var/log/roundcubemail/*.log
{
    daily
    missingok
    rotate 30
    compress
    delaycompress
    notifempty
    create 0644 root root
    sharedscripts
    postrotate
        /bin/systemctl reload dovecot 2>/dev/null || true
    endscript
}
LOGROTATE

echo "  ✓ Log rotation configured"

# ═══════════════════════════════════════════════════════════════════════════
# MOTD
# ═══════════════════════════════════════════════════════════════════════════
cat > /etc/motd << 'MOTD'

  ╔═══════════════════════════════════════════════════════════════╗
  ║          SECURE MAIL SERVER                                  ║
  ║          Postfix + Dovecot + Roundcube + MFA                 ║
  ║          Rocky Linux 10 | Production Environment             ║
  ╠═══════════════════════════════════════════════════════════════╣
  ║  Services: SMTP(25/587/465) IMAP(993) POP3(995) HTTPS(443)  ║
  ║  MFA:      Google Authenticator (TOTP)                       ║
  ║  Webmail:  https://mail.local/roundcubemail                  ║
  ╚═══════════════════════════════════════════════════════════════╝

MOTD

echo "[07] Phase 07 complete: System hardened."
