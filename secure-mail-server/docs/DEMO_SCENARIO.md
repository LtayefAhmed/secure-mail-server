# DEMONSTRATION SCENARIO FOR PROJECT DEFENSE

## Pre-Defense Preparation (Before the Day)

### 1. VM Setup
```bash
# Import project into VM
scp -r secure-mail-server/ root@VM_IP:/root/

# Run deployment
ssh root@VM_IP
cd /root/secure-mail-server
chmod +x deploy.sh scripts/*.sh
bash deploy.sh

# After deployment, setup MFA QR code for demo user
su - mailuser -c 'google-authenticator -t -d -f -r 3 -R 30 -w 3'
# SCREENSHOT/SAVE the QR code and scratch codes
# Scan QR with Google Authenticator on your phone
```

### 2. Client Machine Setup
```
# Add to hosts file:
# Windows: C:\Windows\System32\drivers\etc\hosts
# Linux/Mac: /etc/hosts

192.168.1.100  mail.local
```

### 3. Import CA Certificate (Browser)
```
# Copy from VM:
scp root@192.168.1.100:/etc/pki/tls/mailserver/ca/ca.crt ~/Desktop/

# Import in browser:
# Firefox: Preferences → Privacy & Security → Certificates → Import
# Chrome: Settings → Security → Manage Certificates → Import
```

### 4. Configure Thunderbird (Pre-configured)
```
Account Settings:
  Your Name:    Mail User
  Email:        mailuser@mail.local

Incoming (IMAP):
  Server:       mail.local
  Port:         993
  Security:     SSL/TLS
  Auth:         Normal password

Outgoing (SMTP):
  Server:       mail.local
  Port:         587
  Security:     STARTTLS
  Auth:         Normal password

Credentials:
  Username:     mailuser
  Password:     SecureMail@2026
```

---

## DEFENSE DEMO SCRIPT (Step by Step)

### PART 1: Architecture Overview (2 minutes)
```
"This is a fully automated Secure Mail Server running on Rocky Linux 10.
It integrates Postfix SMTP, Dovecot IMAP, Roundcube Webmail, and
Multi-Factor Authentication using Google Authenticator TOTP."
```

**Show on screen:**
```bash
# Connect to VM console and run:
mailserver-status.sh
```
→ Shows all services running, all ports open, security status.

---

### PART 2: Webmail Access with MFA (3 minutes)

**Step 1:** Open browser → Navigate to `https://mail.local/roundcubemail`
- Show: HTTPS lock icon (self-signed CA, imported)
- Show: Login page appears

**Step 2:** Login with credentials
```
Username: mailuser
Password: SecureMail@2026
```

**Step 3:** Show welcome email in inbox
- "The welcome email was auto-generated during deployment"

**Step 4:** Enable 2FA in Roundcube
- Go to: Settings → 2-Factor Authentication
- Click: Enable
- Scan QR code with phone
- Enter verification code
- "From now on, every webmail login requires a TOTP code"

**Step 5:** Logout and login again
- Enter username + password
- System prompts for OTP code
- Show phone → Google Authenticator → enter code
- "Access granted with two-factor authentication"

**Step 6:** Send test email
- Compose email to `testuser@mail.local`
- Subject: "Defense Demo Test"
- Send
- "Email sent via authenticated SMTP with TLS encryption"

---

### PART 3: Thunderbird Mail Client (2 minutes)

**Step 1:** Open Thunderbird (pre-configured)
- Show: Inbox loaded via IMAPS (port 993)
- Show: Welcome email visible

**Step 2:** Send email from Thunderbird
- To: `testuser@mail.local`
- Subject: "Thunderbird Test"
- Show: Sent successfully via SMTP submission (port 587 with STARTTLS)

**Step 3:** Show Thunderbird account settings
- IMAP: SSL/TLS on port 993
- SMTP: STARTTLS on port 587
- "All connections are encrypted"

---

### PART 4: SSH with MFA (2 minutes)

**Step 1:** Open terminal on client machine
```bash
ssh mailuser@mail.local
```

**Step 2:** Show authentication flow:
```
Password: [enter password]
Verification code: [enter TOTP from phone]
```

**Step 3:** After login, show MOTD banner:
```
"Notice the security banner and MOTD confirming this is the secure mail server"
```

**Step 4:** Show server status:
```bash
mailserver-status.sh
```

---

### PART 5: Security Demonstration (3 minutes)

**Step 1: TLS Verification**
```bash
# Show TLS on SMTP
openssl s_client -starttls smtp -connect mail.local:587 2>/dev/null | head -20
# Point out: TLSv1.3 or TLSv1.2, strong cipher
```

**Step 2: Firewall**
```bash
sudo firewall-cmd --list-all
# Show: Only necessary ports open
```

**Step 3: Fail2ban**
```bash
sudo fail2ban-client status sshd
# Show: active monitoring
# Optionally: attempt 3 bad SSH logins from client → show ban
```

**Step 4: SELinux**
```bash
getenforce
# Output: Enforcing
# "SELinux is in enforcing mode — all services are confined"
```

**Step 5: Certificate Chain**
```bash
openssl verify -CAfile /etc/pki/tls/mailserver/ca/ca.crt \
    /etc/pki/tls/mailserver/server/server.crt
# Output: OK
```

---

### PART 6: Automation & Boot Persistence (1 minute)

**Step 1:** Reboot the VM
```bash
sudo reboot
```

**Step 2:** After boot, immediately run:
```bash
mailserver-status.sh
# All services: active
# All ports: listening
```

**Step 3:** Show health check log:
```bash
cat /var/log/mailserver-healthcheck.log
```

**Step 4:** Access webmail again from browser
- "Server is fully operational after reboot without any manual intervention"

---

### PART 7: Log Monitoring (1 minute)

```bash
# Show real-time authentication log
sudo tail -20 /var/log/dovecot.log

# Show SMTP transactions
sudo tail -20 /var/log/postfix.log

# Show web access
sudo tail -10 /var/log/httpd/mail-ssl-access.log

# Show deployment log
ls -la /var/log/mailserver-deploy/
```

---

## KEY TALKING POINTS

1. **Full Automation**: "One command deploys the entire infrastructure"
2. **Defense in Depth**: "MFA on SSH + Webmail, TLS everywhere, Fail2ban, SELinux enforcing, firewall"
3. **Production Quality**: "Proper certificate chain with local CA, DH parameters, strong ciphers"
4. **Boot Persistent**: "Systemd services + health check ensures availability after reboot"
5. **Multi-Access**: "Webmail (browser), IMAP/SMTP (Thunderbird), SSH (administration)"
6. **Monitoring**: "Centralized logging, Fail2ban intrusion detection, SELinux confinement"

## FALLBACK SCENARIOS

If webmail doesn't load:
```bash
sudo systemctl restart httpd
sudo setsebool -P httpd_can_network_connect on
```

If SSH MFA fails:
```bash
# From VM console:
sudo rm /etc/ssh/sshd_config.d/99-mfa-mailserver.conf
sudo systemctl restart sshd
# Re-demo with password only, explain MFA config
```

If email delivery fails:
```bash
sudo postqueue -p          # Check queue
sudo tail -20 /var/log/postfix.log  # Check errors
sudo postfix flush         # Retry delivery
```
