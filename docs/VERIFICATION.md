# VERIFICATION COMMANDS

## Quick Status Check
```bash
sudo mailserver-status.sh
```

## Service Verification
```bash
# All services status
systemctl status postfix dovecot httpd mariadb fail2ban firewalld sshd

# Individual service check
systemctl is-active postfix && echo "Postfix OK" || echo "Postfix FAILED"
systemctl is-active dovecot && echo "Dovecot OK" || echo "Dovecot FAILED"
systemctl is-active httpd   && echo "Apache OK"  || echo "Apache FAILED"
```

## Port Verification
```bash
ss -tlnp | grep -E ':(25|143|443|465|587|993|995) '
```

## SSL Certificate Verification
```bash
# View certificate
openssl x509 -in /etc/pki/tls/mailserver/server/server.crt -noout -text

# Test SMTP TLS
openssl s_client -starttls smtp -connect 127.0.0.1:587 -CAfile /etc/pki/tls/mailserver/ca/ca.crt

# Test IMAPS
openssl s_client -connect 127.0.0.1:993 -CAfile /etc/pki/tls/mailserver/ca/ca.crt

# Test HTTPS
openssl s_client -connect 127.0.0.1:443 -CAfile /etc/pki/tls/mailserver/ca/ca.crt

# Verify chain
openssl verify -CAfile /etc/pki/tls/mailserver/ca/ca.crt /etc/pki/tls/mailserver/server/server.crt
```

## SMTP Dialog Test
```bash
# Manual SMTP test
telnet 127.0.0.1 25
EHLO test.local
QUIT

# Or with nc
echo -e "EHLO test\nQUIT" | nc -w5 127.0.0.1 25
```

## IMAP Test
```bash
openssl s_client -connect 127.0.0.1:993 -quiet
# Then type:
# a1 LOGIN mailuser SecureMail@2026
# a2 LIST "" "*"
# a3 LOGOUT
```

## Roundcube Webmail Test
```bash
# From the server
curl -sk https://127.0.0.1/roundcubemail/ | head -20

# Check HTTP response code
curl -sk -o /dev/null -w "%{http_code}" https://127.0.0.1/roundcubemail/
```

## MFA Verification
```bash
# Check PAM config
grep pam_google_authenticator /etc/pam.d/sshd

# Check SSH config
grep -i "ChallengeResponse\|KbdInteractive\|AuthenticationMethods" /etc/ssh/sshd_config.d/99-mfa-mailserver.conf

# Test SSH MFA (from another machine)
ssh mailuser@192.168.1.100
# Should prompt for password, then verification code
```

## Fail2ban Verification
```bash
sudo fail2ban-client status
sudo fail2ban-client status sshd
sudo fail2ban-client status postfix
sudo fail2ban-client status dovecot
```

## Firewall Verification
```bash
sudo firewall-cmd --list-all
sudo firewall-cmd --list-ports
sudo firewall-cmd --list-services
```

## SELinux Verification
```bash
getenforce
sestatus
# Check for denials
ausearch -m AVC --start recent 2>/dev/null | head -20
```

## Email Send/Receive Test
```bash
# Send test email via command line
echo "Test email body" | mail -s "Test Subject" mailuser@mail.local

# Check mailbox
ls -la /home/mailuser/Maildir/new/

# Send via SMTP with authentication
swaks --to mailuser@mail.local \
      --from testuser@mail.local \
      --server 127.0.0.1:587 \
      --auth LOGIN \
      --auth-user testuser \
      --auth-password 'TestMail@2026' \
      --tls \
      --header "Subject: SWAKS Test" \
      --body "Test from swaks"
```

## Log Monitoring
```bash
# Real-time mail log
tail -f /var/log/postfix.log

# Dovecot log
tail -f /var/log/dovecot.log

# HTTP access log
tail -f /var/log/httpd/mail-ssl-access.log

# Auth log
journalctl -u sshd -f

# Fail2ban log
tail -f /var/log/fail2ban.log
```

## Boot Verification
```bash
# Check health check service
systemctl status mailserver-ready.service
cat /var/log/mailserver-healthcheck.log

# Verify all services enabled
for svc in postfix dovecot httpd mariadb fail2ban firewalld; do
    echo "${svc}: $(systemctl is-enabled ${svc})"
done
```
