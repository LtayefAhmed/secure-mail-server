#!/bin/bash
###############################################################################
# PHASE 08: Demo User Creation
###############################################################################
set -euo pipefail

# ── LOAD ENVIRONMENT VARIABLES ──────────────────────────────────────────
DEMO_USER="${DEMO_USER:-mailuser}"
DEMO_PASS="${DEMO_PASS:-SecureMail@2026}"
MAIL_DOMAIN="${MAIL_DOMAIN:-mail.local}"

echo "[08] Creating demo user: ${DEMO_USER}..."

# ── CREATE USER ──────────────────────────────────────────────────────────
if id "${DEMO_USER}" &>/dev/null; then
    echo "  User ${DEMO_USER} already exists, updating..."
    echo "${DEMO_USER}:${DEMO_PASS}" | chpasswd
else
    useradd -m -s /bin/bash "${DEMO_USER}"
    echo "${DEMO_USER}:${DEMO_PASS}" | chpasswd
    echo "  ✓ User ${DEMO_USER} created"
fi

# ── CREATE MAILDIR ───────────────────────────────────────────────────────
echo "[08] Creating Maildir structure..."
mkdir -p /home/${DEMO_USER}/Maildir/{new,cur,tmp}
mkdir -p /home/${DEMO_USER}/Maildir/.Sent/{new,cur,tmp}
mkdir -p /home/${DEMO_USER}/Maildir/.Drafts/{new,cur,tmp}
mkdir -p /home/${DEMO_USER}/Maildir/.Trash/{new,cur,tmp}
mkdir -p /home/${DEMO_USER}/Maildir/.Junk/{new,cur,tmp}
mkdir -p /home/${DEMO_USER}/Maildir/.Archive/{new,cur,tmp}
chown -R ${DEMO_USER}:${DEMO_USER} /home/${DEMO_USER}/Maildir
chmod -R 700 /home/${DEMO_USER}/Maildir

echo "  ✓ Maildir structure created"

# ── PRE-CONFIGURE GOOGLE AUTHENTICATOR FOR DEMO USER ─────────────────────
echo "[08] Pre-configuring Google Authenticator for ${DEMO_USER}..."

# Generate a deterministic secret for demo (or random in production)
TOTP_SECRET=$(head -c 10 /dev/urandom | base32 | head -c 16)

# Create google-authenticator config for the user
cat > /home/${DEMO_USER}/.google_authenticator << GAUTH
${TOTP_SECRET}
" RATE_LIMIT 3 30
" WINDOW_SIZE 3
" DISALLOW_REUSE
" TOTP_AUTH
$(head -c 4 /dev/urandom | od -An -tx4 | tr -d ' ')
$(head -c 4 /dev/urandom | od -An -tx4 | tr -d ' ')
$(head -c 4 /dev/urandom | od -An -tx4 | tr -d ' ')
$(head -c 4 /dev/urandom | od -An -tx4 | tr -d ' ')
$(head -c 4 /dev/urandom | od -An -tx4 | tr -d ' ')
GAUTH

chown ${DEMO_USER}:${DEMO_USER} /home/${DEMO_USER}/.google_authenticator
chmod 400 /home/${DEMO_USER}/.google_authenticator

echo ""
echo "  ╔═══════════════════════════════════════════════════════════╗"
echo "  ║  DEMO USER MFA SECRET                                   ║"
echo "  ╠═══════════════════════════════════════════════════════════╣"
echo "  ║  User:   ${DEMO_USER}"
echo "  ║  Secret: ${TOTP_SECRET}"
echo "  ║                                                          ║"
echo "  ║  Add this secret to Google Authenticator app:            ║"
echo "  ║  App → Add account → Enter setup key → paste secret     ║"
echo "  ║                                                          ║"
echo "  ║  OR re-run interactively for QR code:                    ║"
echo "  ║  su - ${DEMO_USER} -c 'setup-mfa.sh'                    ║"
echo "  ╚═══════════════════════════════════════════════════════════╝"
echo ""

# Save secret to a file for reference
cat > /root/demo-mfa-info.txt << MFAINFO
═══════════════════════════════════════════════════════════════
DEMO USER MFA INFORMATION
═══════════════════════════════════════════════════════════════
Username:    ${DEMO_USER}
Password:    ${DEMO_PASS}
TOTP Secret: ${TOTP_SECRET}

To get QR code, run as root:
  su - ${DEMO_USER} -c 'google-authenticator -t -d -f -r 3 -R 30 -w 3'

Scan QR code with:
  - Google Authenticator
  - Authy
  - Microsoft Authenticator
  - FreeOTP
═══════════════════════════════════════════════════════════════
MFAINFO

chmod 600 /root/demo-mfa-info.txt

# ── CREATE SECOND TEST USER ──────────────────────────────────────────────
echo "[08] Creating second test user: testuser..."
if ! id "testuser" &>/dev/null; then
    useradd -m -s /bin/bash testuser
    echo "testuser:TestMail@2026" | chpasswd
    mkdir -p /home/testuser/Maildir/{new,cur,tmp}
    chown -R testuser:testuser /home/testuser/Maildir
    chmod -R 700 /home/testuser/Maildir
    echo "  ✓ testuser created (for sending/receiving test emails)"
fi

# ── DELIVER WELCOME EMAIL ────────────────────────────────────────────────
echo "[08] Preparing welcome email..."
WELCOME_DATE=$(date -R)
cat > /home/${DEMO_USER}/Maildir/new/welcome.$(date +%s).mail.local << WELCOME
From: admin@${MAIL_DOMAIN}
To: ${DEMO_USER}@${MAIL_DOMAIN}
Subject: Welcome to Secure Mail Server
Date: ${WELCOME_DATE}
Content-Type: text/plain; charset=UTF-8

Welcome to the Secure Mail Server!

Your account has been configured with:
- IMAP access (port 993, SSL/TLS)
- SMTP access (port 587, STARTTLS / port 465, SSL)
- Webmail access at https://mail.local/roundcubemail

Multi-Factor Authentication (MFA) is enabled:
- SSH: Password + TOTP code (separate prompts)
- Webmail: Enable 2FA in Settings → 2-Factor Authentication
- Thunderbird: Standard password over encrypted TLS connection

For any issues, contact the system administrator.

-- 
Secure Mail Server Administration
WELCOME

chown ${DEMO_USER}:${DEMO_USER} /home/${DEMO_USER}/Maildir/new/welcome.*.mail.local

echo "  ✓ Welcome email delivered"

echo "[08] Phase 08 complete: Demo users created."
echo "     ${DEMO_USER} / ${DEMO_PASS}"
echo "     testuser / TestMail@2026"
