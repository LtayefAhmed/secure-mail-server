#!/bin/bash
###############################################################################
# PHASE 06: Firewall Configuration (firewalld)
###############################################################################
set -euo pipefail

echo "[06] Configuring firewalld..."

# Ensure firewalld is running
systemctl enable --now firewalld

# Set default zone
firewall-cmd --set-default-zone=public

echo "[06] Opening required ports..."

# ── SSH ──────────────────────────────────────────────────────────────────
firewall-cmd --permanent --add-service=ssh
echo "  ✓ SSH (22/tcp)"

# ── HTTP/HTTPS ───────────────────────────────────────────────────────────
firewall-cmd --permanent --add-service=http
firewall-cmd --permanent --add-service=https
echo "  ✓ HTTP (80/tcp) + HTTPS (443/tcp)"

# ── SMTP ─────────────────────────────────────────────────────────────────
firewall-cmd --permanent --add-service=smtp
echo "  ✓ SMTP (25/tcp)"

# ── SMTP Submission ─────────────────────────────────────────────────────
firewall-cmd --permanent --add-port=587/tcp
echo "  ✓ SMTP Submission (587/tcp)"

# ── SMTPS ────────────────────────────────────────────────────────────────
firewall-cmd --permanent --add-service=smtps
echo "  ✓ SMTPS (465/tcp)"

# ── IMAPS ────────────────────────────────────────────────────────────────
firewall-cmd --permanent --add-service=imaps
echo "  ✓ IMAPS (993/tcp)"

# ── IMAP (STARTTLS) ─────────────────────────────────────────────────────
firewall-cmd --permanent --add-port=143/tcp
echo "  ✓ IMAP (143/tcp)"

# ── POP3S ────────────────────────────────────────────────────────────────
firewall-cmd --permanent --add-service=pop3s
echo "  ✓ POP3S (995/tcp)"

# ── RELOAD ───────────────────────────────────────────────────────────────
echo "[06] Reloading firewall..."
firewall-cmd --reload

# ── VERIFY ───────────────────────────────────────────────────────────────
echo "[06] Active firewall rules:"
firewall-cmd --list-all

# ── RICH RULES FOR RATE LIMITING ─────────────────────────────────────────
echo "[06] Adding rate-limiting rules..."
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" service name="smtp" limit value="10/m" accept' 2>/dev/null || true
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" port port="587" protocol="tcp" limit value="10/m" accept' 2>/dev/null || true
firewall-cmd --reload

echo "  ✓ Rate limiting applied to SMTP services"

echo "[06] Phase 06 complete: Firewall configured."
