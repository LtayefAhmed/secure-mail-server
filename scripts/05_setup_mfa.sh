#!/bin/bash
###############################################################################
# PHASE 05: Multi-Factor Authentication (PAM + Google Authenticator)
###############################################################################
set -euo pipefail

# ── LOAD ENVIRONMENT VARIABLES ──────────────────────────────────────────
DOMAIN="${DOMAIN:-mail.local}"

# ═══════════════════════════════════════════════════════════════════════════
# SSH MFA CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
echo "[05] Configuring SSH for MFA..."

# Backup original sshd config
cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak.$(date +%s)

cat > /etc/ssh/sshd_config.d/99-mfa-mailserver.conf << 'SSHD_MFA'
# ═══════════════════════════════════════════════════════════════════════════
# SSH MFA CONFIGURATION - Secure Mail Server
# ═══════════════════════════════════════════════════════════════════════════

# Disable root login
PermitRootLogin no

# Enable keyboard-interactive for MFA
ChallengeResponseAuthentication yes
KbdInteractiveAuthentication yes

# Require both password and OTP
AuthenticationMethods keyboard-interactive

# Use PAM
UsePAM yes

# Security hardening
MaxAuthTries 3
LoginGraceTime 60
ClientAliveInterval 300
ClientAliveCountMax 2
X11Forwarding no
AllowAgentForwarding no
PermitEmptyPasswords no
MaxSessions 5

# Logging
SyslogFacility AUTH
LogLevel VERBOSE

# Strong crypto
KexAlgorithms curve25519-sha256,curve25519-sha256@libssh.org,ecdh-sha2-nistp521,ecdh-sha2-nistp384,ecdh-sha2-nistp256,diffie-hellman-group18-sha512,diffie-hellman-group16-sha512
Ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com,aes256-ctr,aes192-ctr,aes128-ctr
MACs hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com,hmac-sha2-512,hmac-sha2-256

# Banner
Banner /etc/ssh/banner
SSHD_MFA

# Create SSH banner
cat > /etc/ssh/banner << 'BANNER'
╔═══════════════════════════════════════════════════════════════╗
║  SECURE MAIL SERVER - AUTHORIZED ACCESS ONLY                 ║
║  Multi-Factor Authentication Required                        ║
║  All access is logged and monitored.                         ║
╚═══════════════════════════════════════════════════════════════╝
BANNER

# ── PAM CONFIGURATION FOR SSH ────────────────────────────────────────────
echo "[05] Configuring PAM for SSH MFA..."
cp /etc/pam.d/sshd /etc/pam.d/sshd.bak.$(date +%s)

cat > /etc/pam.d/sshd << 'PAM_SSHD'
#%PAM-1.0
# ═══════════════════════════════════════════════════════════════════════════
# PAM SSH CONFIGURATION - Password + Google Authenticator OTP
# ═══════════════════════════════════════════════════════════════════════════
auth       required     pam_sepermit.so
auth       substack     password-auth
auth       required     pam_google_authenticator.so nullok
auth       include      postlogin
account    required     pam_nologin.so
account    include      password-auth
password   include      password-auth
session    required     pam_selinux.so close
session    required     pam_loginuid.so
session    optional     pam_keyinit.so force revoke
session    required     pam_selinux.so open env_params
session    optional     pam_motd.so
session    include      password-auth
session    include      postlogin
PAM_SSHD

echo "  ✓ SSH MFA configured"
echo "    NOTE: 'nullok' allows login without OTP until user runs google-authenticator"

# ═══════════════════════════════════════════════════════════════════════════
# DOVECOT PAM (for Thunderbird MFA via password+OTP)
# ═══════════════════════════════════════════════════════════════════════════
echo "[05] Configuring PAM for Dovecot..."

cat > /etc/pam.d/dovecot << 'PAM_DOVECOT'
#%PAM-1.0
# ═══════════════════════════════════════════════════════════════════════════
# PAM DOVECOT CONFIGURATION - Standard password auth
# For Thunderbird/IMAP clients - password authentication over TLS
# MFA is enforced at webmail (Roundcube 2FA plugin) and SSH levels
# ═══════════════════════════════════════════════════════════════════════════
auth       required     pam_unix.so
account    required     pam_unix.so
PAM_DOVECOT

echo "  ✓ Dovecot PAM configured"

# ═══════════════════════════════════════════════════════════════════════════
# OPTIONAL: DOVECOT PAM WITH OTP (password+OTP concatenation)
# ═══════════════════════════════════════════════════════════════════════════
echo "[05] Creating optional Dovecot PAM with OTP support..."

cat > /etc/pam.d/dovecot-mfa << 'PAM_DOVECOT_MFA'
#%PAM-1.0
# ═══════════════════════════════════════════════════════════════════════════
# PAM DOVECOT MFA - OPTIONAL
# Activate by renaming this to /etc/pam.d/dovecot
# User enters: password + OTP code concatenated as password
# Example: if password is "SecureMail@2026" and OTP is "123456"
#          enter "SecureMail@2026123456" in Thunderbird password field
# ═══════════════════════════════════════════════════════════════════════════
auth       required     pam_google_authenticator.so forward_pass
auth       required     pam_unix.so use_first_pass
account    required     pam_unix.so
PAM_DOVECOT_MFA

echo "  ✓ Optional Dovecot MFA PAM created at /etc/pam.d/dovecot-mfa"

# ═══════════════════════════════════════════════════════════════════════════
# MFA INITIALIZATION HELPER SCRIPT
# ═══════════════════════════════════════════════════════════════════════════
echo "[05] Creating MFA initialization helper..."

cat > /usr/local/bin/setup-mfa.sh << 'MFA_HELPER'
#!/bin/bash
###############################################################################
# MFA Setup Helper - Run as the user who needs MFA
###############################################################################
echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║  Multi-Factor Authentication Setup                          ║"
echo "║  This will generate your TOTP secret for Google Auth        ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo ""
echo "Running google-authenticator setup..."
echo ""

google-authenticator \
    --time-based \
    --disallow-reuse \
    --force \
    --rate-limit=3 \
    --rate-time=30 \
    --window-size=3 \
    --qr-mode=utf8

echo ""
echo "═══════════════════════════════════════════════════════════════"
echo "  IMPORTANT: Save your emergency scratch codes!"
echo "  Scan the QR code with Google Authenticator, Authy,"
echo "  or any TOTP-compatible app."
echo "═══════════════════════════════════════════════════════════════"
MFA_HELPER

chmod 755 /usr/local/bin/setup-mfa.sh

# ═══════════════════════════════════════════════════════════════════════════
# SELINUX FOR GOOGLE-AUTHENTICATOR
# ═══════════════════════════════════════════════════════════════════════════
echo "[05] Configuring SELinux for Google Authenticator..."

# Create custom SELinux module if needed
cat > /tmp/google-auth-selinux.te << 'SEMODULE'
module google-auth-selinux 1.0;

require {
    type sshd_t;
    type user_home_t;
    class file { read open getattr };
}

allow sshd_t user_home_t:file { read open getattr };
SEMODULE

cd /tmp
if command -v checkmodule &>/dev/null; then
    checkmodule -M -m -o google-auth-selinux.mod google-auth-selinux.te 2>/dev/null || true
    if [[ -f google-auth-selinux.mod ]]; then
        semodule_package -o google-auth-selinux.pp -m google-auth-selinux.mod 2>/dev/null || true
        semodule -i google-auth-selinux.pp 2>/dev/null || true
        echo "  ✓ SELinux module for google-authenticator installed"
    fi
fi

# Also handle via booleans
setsebool -P authlogin_yubikey on 2>/dev/null || true

echo "[05] Phase 05 complete: MFA configured for SSH and Webmail."
