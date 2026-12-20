# TROUBLESHOOTING GUIDE

## 1. Postfix Won't Start

```bash
# Check config syntax
postfix check

# Check logs
journalctl -u postfix --no-pager -n 50
tail -50 /var/log/postfix.log

# Common fixes
postfix set-permissions
systemctl restart postfix
```

**Common issues:**
- `fatal: parameter "compatibility_level"`: Remove or adjust `compatibility_level` in main.cf
- TLS cert path wrong: Verify cert files exist at paths in main.cf
- Port conflict: `ss -tlnp | grep :25` — another process on port 25

## 2. Dovecot Won't Start

```bash
# Validate config
doveconf -n 2>&1 | head -50

# Check logs
journalctl -u dovecot --no-pager -n 50
tail -50 /var/log/dovecot.log

# Permission issues
ls -la /etc/pki/tls/mailserver/server/
# Key file must be readable by dovecot
chmod 640 /etc/pki/tls/mailserver/server/server.key
chgrp dovecot /etc/pki/tls/mailserver/server/server.key
```

**Common issues:**
- `ssl_cert: Can't open file`: Verify cert paths in 10-ssl.conf
- `auth: Error: PAM(username): Unknown user`: User doesn't exist in system

## 3. Roundcube Login Fails

```bash
# Check Roundcube logs
tail -50 /var/log/roundcubemail/errors.log

# Test IMAP connectivity from localhost
openssl s_client -connect 127.0.0.1:993 -quiet 2>/dev/null <<< "a1 LOGIN mailuser SecureMail@2026"

# Check Apache errors
tail -50 /var/log/httpd/mail-ssl-error.log

# SELinux blocking?
ausearch -m AVC -ts recent 2>/dev/null | grep httpd
setsebool -P httpd_can_network_connect on

# PHP errors
php -m | grep -E "mysql|mbstring|intl|xml|gd"
```

**Common issues:**
- `IMAP Error: Login failed`: Check Dovecot is running and PAM config
- Database connection error: Check MariaDB credentials in config.inc.php
- Blank page: PHP module missing — install php-mysqlnd, php-xml, php-mbstring
- `Permission denied`: SELinux — run `setsebool -P httpd_can_network_connect on`

## 4. Cannot Access Webmail from Browser

```bash
# Check Apache is listening on 443
ss -tlnp | grep :443

# Check firewall
firewall-cmd --list-all | grep -E "443|https"

# Check from server
curl -sk https://127.0.0.1/roundcubemail/

# DNS resolution (on client machine)
# Add to C:\Windows\System32\drivers\etc\hosts (Windows)
# or /etc/hosts (Linux/Mac):
# 192.168.1.100  mail.local

# SSL certificate issue in browser
# Import CA cert: /etc/pki/tls/mailserver/ca/ca.crt into browser
```

## 5. SSH MFA Not Working

```bash
# Check sshd config
sshd -T 2>/dev/null | grep -iE "challenge|kbd|authentication"

# Check PAM
cat /etc/pam.d/sshd | grep google

# User has google-authenticator configured?
ls -la /home/mailuser/.google_authenticator

# Re-run setup for user
su - mailuser -c 'google-authenticator -t -d -f -r 3 -R 30 -w 3'

# SELinux blocking PAM?
ausearch -m AVC -ts recent | grep -i google
# Fix:
setsebool -P authlogin_yubikey on

# Test sshd config
sshd -t
systemctl restart sshd
```

**If locked out:**
```bash
# From VMware console (direct VM access, not SSH):
# 1. Login as root from console
# 2. Fix PAM:
cp /etc/pam.d/sshd.bak.* /etc/pam.d/sshd
# 3. Or disable MFA temporarily:
rm /etc/ssh/sshd_config.d/99-mfa-mailserver.conf
systemctl restart sshd
```

## 6. Thunderbird Cannot Connect

**IMAP Settings:**
```
Server:   192.168.1.100  (or mail.local if hosts file configured)
Port:     993
Security: SSL/TLS
Auth:     Normal password
Username: mailuser
Password: SecureMail@2026
```

**SMTP Settings:**
```
Server:   192.168.1.100
Port:     587
Security: STARTTLS
Auth:     Normal password
Username: mailuser
Password: SecureMail@2026
```

**Certificate error in Thunderbird:**
1. Accept the self-signed certificate when prompted
2. Or import CA cert: Tools → Preferences → Privacy & Security → View Certificates → Import → ca.crt

```bash
# Copy CA cert to access from client
# On server:
cat /etc/pki/tls/mailserver/ca/ca.crt
# Copy output and save as ca.crt on client machine
```

## 7. Fail2ban Issues

```bash
# Check status
fail2ban-client status

# If jail not starting
fail2ban-client -vvv start

# Check filter works
fail2ban-regex /var/log/postfix.log /etc/fail2ban/filter.d/postfix.conf

# Unban an IP
fail2ban-client set sshd unbanip 192.168.1.50

# Log missing?
touch /var/log/postfix.log
touch /var/log/dovecot.log
mkdir -p /var/log/roundcubemail
touch /var/log/roundcubemail/errors.log
systemctl restart fail2ban
```

## 8. SELinux Denials

```bash
# Check for denials
ausearch -m AVC --start recent
grep "denied" /var/log/audit/audit.log | tail -20

# Generate fix module
ausearch -m AVC --start recent | audit2allow -M mailserver-fix
semodule -i mailserver-fix.pp

# Common booleans
setsebool -P httpd_can_network_connect on
setsebool -P httpd_can_sendmail on
setsebool -P httpd_can_network_connect_db on
setsebool -P authlogin_yubikey on

# Restore contexts
restorecon -Rv /usr/share/roundcubemail
restorecon -Rv /etc/postfix
restorecon -Rv /etc/dovecot
```

## 9. Email Delivery Issues

```bash
# Check mail queue
postqueue -p

# Flush queue
postqueue -f

# Delete all queued mail
postsuper -d ALL

# Check postfix logs
tail -100 /var/log/postfix.log | grep -E "reject|error|warning|fatal"

# Verify domains
postconf mydestination
postconf mynetworks
```

## 10. Network Issues (VMware)

```bash
# Check IP
ip addr show

# Check gateway
ip route

# Verify bridged mode in VMware:
# VM → Settings → Network Adapter → Bridged

# Reset network
nmcli con show
nmcli con up "Wired connection 1"

# DNS resolution
nslookup mail.local 127.0.0.1
dig mail.local
```

## Emergency Recovery Script
```bash
#!/bin/bash
# Run as root from VMware console if everything breaks
systemctl stop fail2ban
cp /etc/pam.d/sshd.bak.* /etc/pam.d/sshd 2>/dev/null
rm -f /etc/ssh/sshd_config.d/99-mfa-mailserver.conf
systemctl restart sshd
systemctl restart postfix
systemctl restart dovecot
systemctl restart httpd
systemctl restart mariadb
echo "Emergency recovery complete - MFA disabled, services restarted"
```
