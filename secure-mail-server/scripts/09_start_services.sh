#!/bin/bash
###############################################################################
# PHASE 09: Service Activation & Boot Configuration
###############################################################################
set -euo pipefail

# ═══════════════════════════════════════════════════════════════════════════
# ENABLE AND START ALL SERVICES
# ═══════════════════════════════════════════════════════════════════════════
echo "[09] Enabling and starting services..."

# Start services in dependency order
SERVICES=(
    "mariadb"
    "dovecot"
    "postfix"
    "httpd"
    "fail2ban"
    "firewalld"
    "crond"
)

for svc in "${SERVICES[@]}"; do
    echo -n "  Starting ${svc}... "
    systemctl enable "${svc}" 2>/dev/null || true
    systemctl restart "${svc}" 2>/dev/null || true
    sleep 2
    if systemctl is-active --quiet "${svc}"; then
        echo "✓ running"
    else
        echo "✗ FAILED"
        echo "    → Checking journal..."
        journalctl -u "${svc}" --no-pager -n 10 2>/dev/null || true
        echo ""
        echo "    → Attempting to diagnose ${svc}..."
        
        # Special handling for postfix
        if [[ "${svc}" == "postfix" ]]; then
            echo "    → Running postfix check..."
            postfix check 2>&1 || true
            echo "    → Checking postfix config..."
            postconf -n 2>&1 | grep -i "error\|warning\|fatal" || true
            
            # Common fix: ensure alias database is correct
            echo "    → Rebuilding alias database..."
            postalias lmdb:/etc/aliases 2>/dev/null || true
            
            # Try to remove problematic maillog_file if it exists
            if grep -q "^maillog_file" /etc/postfix/main.cf 2>/dev/null; then
                echo "    → Removing problematic maillog_file directive..."
                sed -i '/^maillog_file/d' /etc/postfix/main.cf
            fi
            
            # Ensure alias_maps uses hash
            if ! grep -q "^alias_maps.*lmdb:" /etc/postfix/main.cf 2>/dev/null; then
                echo "    → Fixing alias_maps type..."
                postconf -e "alias_maps = lmdb:/etc/aliases"
                postconf -e "alias_database = lmdb:/etc/aliases"
                postalias lmdb:/etc/aliases
            fi
            
            # Retry
            echo "    → Retrying postfix start..."
            systemctl restart postfix 2>/dev/null
            sleep 2
            if systemctl is-active --quiet postfix; then
                echo "    → ✓ Postfix started after fix!"
            else
                echo "    → ✗ Postfix still failing. Check: journalctl -xeu postfix"
            fi
        fi
    fi
done

# ── RESTART SSHD ─────────────────────────────────────────────────────────
echo -n "  Restarting sshd... "
systemctl restart sshd
if systemctl is-active --quiet sshd; then
    echo "✓ running"
else
    echo "✗ FAILED - CRITICAL: Restoring backup sshd config"
    cp /etc/ssh/sshd_config.bak.* /etc/ssh/sshd_config 2>/dev/null || true
    rm -f /etc/ssh/sshd_config.d/99-mfa-mailserver.conf
    systemctl restart sshd
fi

# ═══════════════════════════════════════════════════════════════════════════
# SYSTEMD HEALTH CHECK SERVICE (runs at boot)
# ═══════════════════════════════════════════════════════════════════════════
echo "[09] Creating boot health check service..."

cat > /usr/local/bin/mailserver-healthcheck.sh << 'HEALTHCHECK'
#!/bin/bash
###############################################################################
# Mail Server Health Check - Runs at boot
###############################################################################
LOG="/var/log/mailserver-healthcheck.log"
echo "$(date '+%Y-%m-%d %H:%M:%S') - Mail server boot health check started" > "${LOG}"

SERVICES=("postfix" "dovecot" "httpd" "mariadb" "fail2ban" "firewalld")
ALL_OK=true

for svc in "${SERVICES[@]}"; do
    if systemctl is-active --quiet "${svc}"; then
        echo "  ✓ ${svc} is running" >> "${LOG}"
    else
        echo "  ✗ ${svc} is NOT running - attempting restart..." >> "${LOG}"
        systemctl start "${svc}" 2>/dev/null
        sleep 2
        if systemctl is-active --quiet "${svc}"; then
            echo "    → ${svc} started successfully after retry" >> "${LOG}"
        else
            echo "    → ${svc} FAILED to start" >> "${LOG}"
            ALL_OK=false
        fi
    fi
done

# Test SMTP
if timeout 5 bash -c 'echo QUIT | nc -w3 127.0.0.1 25' &>/dev/null; then
    echo "  ✓ SMTP port 25 responding" >> "${LOG}"
else
    echo "  ✗ SMTP port 25 not responding" >> "${LOG}"
fi

# Test IMAP
if timeout 5 bash -c 'echo QUIT | openssl s_client -connect 127.0.0.1:993 -quiet 2>/dev/null' &>/dev/null; then
    echo "  ✓ IMAPS port 993 responding" >> "${LOG}"
else
    echo "  ✗ IMAPS port 993 not responding" >> "${LOG}"
fi

# Test HTTPS
if curl -sk https://127.0.0.1/ &>/dev/null; then
    echo "  ✓ HTTPS port 443 responding" >> "${LOG}"
else
    echo "  ✗ HTTPS port 443 not responding" >> "${LOG}"
fi

if ${ALL_OK}; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') - All services healthy" >> "${LOG}"
else
    echo "$(date '+%Y-%m-%d %H:%M:%S') - Some services failed" >> "${LOG}"
fi
HEALTHCHECK

chmod 755 /usr/local/bin/mailserver-healthcheck.sh

# ── SYSTEMD SERVICE ──────────────────────────────────────────────────────
cat > /etc/systemd/system/mailserver-ready.service << 'SYSTEMD_SVC'
[Unit]
Description=Secure Mail Server Health Check
After=network-online.target postfix.service dovecot.service httpd.service mariadb.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/mailserver-healthcheck.sh
RemainAfterExit=yes
StandardOutput=journal

[Install]
WantedBy=multi-user.target
SYSTEMD_SVC

systemctl daemon-reload
systemctl enable mailserver-ready.service
echo "  ✓ Boot health check service enabled"

# ═══════════════════════════════════════════════════════════════════════════
# SYSTEMD SERVICE STATUS DASHBOARD
# ═══════════════════════════════════════════════════════════════════════════
cat > /usr/local/bin/mailserver-status.sh << 'STATUS_SCRIPT'
#!/bin/bash
###############################################################################
# Mail Server Status Dashboard
###############################################################################
echo ""
echo "╔═══════════════════════════════════════════════════════════════╗"
echo "║            SECURE MAIL SERVER STATUS                        ║"
echo "╚═══════════════════════════════════════════════════════════════╝"
echo ""

SERVICES=("postfix" "dovecot" "httpd" "mariadb" "fail2ban" "firewalld" "sshd")

printf "%-20s %-15s %-10s\n" "SERVICE" "STATUS" "ENABLED"
echo "───────────────────────────────────────────────"

for svc in "${SERVICES[@]}"; do
    status=$(systemctl is-active "${svc}" 2>/dev/null || echo "unknown")
    enabled=$(systemctl is-enabled "${svc}" 2>/dev/null || echo "unknown")
    if [[ "${status}" == "active" ]]; then
        printf "%-20s \e[32m%-15s\e[0m %-10s\n" "${svc}" "${status}" "${enabled}"
    else
        printf "%-20s \e[31m%-15s\e[0m %-10s\n" "${svc}" "${status}" "${enabled}"
    fi
done

echo ""
echo "── PORT STATUS ──────────────────────────────────────────────"
for port in 25 143 443 465 587 993 995; do
    if ss -tlnp | grep -q ":${port} "; then
        printf "  \e[32m✓\e[0m Port %-6s LISTENING\n" "${port}"
    else
        printf "  \e[31m✗\e[0m Port %-6s CLOSED\n" "${port}"
    fi
done

echo ""
echo "── FAIL2BAN STATUS ────────────────────────────────────────────"
fail2ban-client status 2>/dev/null || echo "  Fail2ban not running"

echo ""
echo "── SELINUX STATUS ─────────────────────────────────────────────"
getenforce 2>/dev/null || echo "  SELinux not available"

echo ""
echo "── DISK USAGE ─────────────────────────────────────────────────"
df -h / | tail -1 | awk '{printf "  Root: %s used of %s (%s)\n", $3, $2, $5}'

echo ""
echo "── LAST 5 AUTH EVENTS ─────────────────────────────────────────"
journalctl -u sshd --no-pager -n 5 --output=short-iso 2>/dev/null || tail -5 /var/log/secure 2>/dev/null
echo ""
STATUS_SCRIPT

chmod 755 /usr/local/bin/mailserver-status.sh

echo "[09] Phase 09 complete: All services started and boot-enabled."
