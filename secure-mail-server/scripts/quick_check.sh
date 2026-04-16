#!/bin/bash
echo "=== SERVICES ==="
for svc in postfix dovecot httpd mariadb fail2ban firewalld sshd; do
    status=$(systemctl is-active $svc 2>/dev/null)
    echo "  $svc: $status"
done

echo ""
echo "=== PORTS ==="
for port in 25 143 443 465 587 993 995 22; do
    if ss -tlnp | grep -q ":${port} "; then
        echo "  Port $port: LISTENING"
    else
        echo "  Port $port: CLOSED"
    fi
done

echo ""
echo "=== SMTP TEST ==="
echo "EHLO test" | timeout 5 nc -w3 127.0.0.1 25 2>/dev/null | head -3

echo ""
echo "=== HTTPS TEST ==="
curl -sk -o /dev/null -w "HTTPS: HTTP %{http_code}" https://127.0.0.1/ 2>/dev/null
echo ""
curl -sk -o /dev/null -w "Roundcube: HTTP %{http_code}" https://127.0.0.1/roundcubemail/ 2>/dev/null
echo ""

echo ""
echo "=== SSL CERTS ==="
if openssl verify -CAfile /etc/pki/tls/mailserver/ca/ca.crt /etc/pki/tls/mailserver/server/server.crt 2>/dev/null | grep -q "OK"; then
    echo "  Certs: VALID"
else
    echo "  Certs: INVALID"
fi

echo ""
echo "=== SELINUX ==="
getenforce 2>/dev/null || echo "Not available"

echo ""
echo "=== DONE ==="
