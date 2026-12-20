# Secure Linux Mail Server Infrastructure with MFA
## Engineering Project Report

---

**Institution:** [Your Institution Name]
**Department:** Computer Science / Network & Systems Engineering
**Project Title:** Secure Linux Mail Server Infrastructure with Multi-Factor Authentication
**Platform:** Rocky Linux 10 (Minimal Installation)
**Document Version:** 1.0
**Date:** 2025

---

## Table of Contents

1. Abstract
2. Objectives
3. Problem Statement
4. System Architecture
5. Functional Description
6. Technical Implementation
7. Security Strategy
8. MFA Integration
9. Network Configuration
10. Deployment Methodology
11. Testing Procedures
12. Demonstration Scenario
13. Troubleshooting
14. Conclusion
15. Future Improvements

---

## 1. Abstract

This report documents the design, implementation, and deployment of a secure enterprise-grade Linux mail server infrastructure on Rocky Linux 10. The system integrates Postfix (SMTP), Dovecot (IMAP/POP3), Roundcube (webmail), and a Multi-Factor Authentication (MFA) layer based on Google Authenticator TOTP via the Linux Pluggable Authentication Module (PAM) framework.

The infrastructure enforces TLS 1.2+ across all communication channels, applies SELinux mandatory access control in enforcing mode, implements rate-limiting and automated IP banning via Fail2ban, and exposes all services through a firewalld-managed zone policy. The system is fully automated: a single shell script (`deploy.sh`) provisions the complete stack from a minimal OS installation to a production-ready, demonstration-capable server.

The architecture serves as both a functional mail server and an educational demonstration of defense-in-depth security principles applicable in enterprise Linux environments.

---

## 2. Objectives

**Primary Objectives:**
- Deploy a fully operational SMTP + IMAP mail infrastructure on Rocky Linux 10
- Enforce Multi-Factor Authentication (TOTP) for webmail, IMAP, and SSH access
- Implement TLS encryption on all client-server communications
- Achieve full one-command automated deployment

**Secondary Objectives:**
- Configure SELinux in enforcing mode with appropriate policy context
- Deploy Fail2ban with per-service jails for intrusion prevention
- Provide a production-quality Roundcube webmail interface over HTTPS
- Enable demonstration-ready logging for defense presentation
- Create a systemd service unit ensuring automatic post-boot operation

---

## 3. Problem Statement

Modern mail server deployments face multiple attack vectors: brute-force authentication attacks, credential theft, man-in-the-middle interception, and unauthorized relay abuse. A minimal Rocky Linux installation provides no mail capability and no hardened defaults.

The challenge is to transform a minimal OS installation into a fully secured, multi-service mail infrastructure that:
1. Authenticates users with two independent factors (password + OTP)
2. Encrypts all data in transit using current TLS standards
3. Limits attack surface through strict firewall policy
4. Automatically recovers after reboot without manual intervention
5. Provides a browser-accessible interface requiring no specialized client software

This project addresses each vector through a layered security architecture implemented entirely through open-source Linux components.

---

## 4. System Architecture

### 4.1 Component Stack

| Layer | Component | Version | Role |
|-------|-----------|---------|------|
| OS | Rocky Linux 10 | 10.x | Base system |
| MTA | Postfix | 3.x | SMTP server |
| MDA | Dovecot | 2.x | IMAP/POP3/LMTP |
| Webmail | Roundcube | 1.6.x | Browser UI |
| Web Server | Nginx | 1.x | HTTPS/Reverse proxy |
| App Server | PHP-FPM | 8.2 | PHP runtime |
| Database | MariaDB | 10.x | Roundcube data |
| MFA | Google Authenticator PAM | 1.x | TOTP second factor |
| Firewall | firewalld | — | Zone-based packet filtering |
| IPS | Fail2ban | 1.x | IP banning |
| MAC | SELinux | — | Mandatory access control |
| PKI | OpenSSL | 3.x | TLS/SSL certificates |

### 4.2 Architecture Layers

**Layer 0 — Hardware/Hypervisor:** VMware Workstation Pro, Bridged Network Adapter, Static IP assignment.

**Layer 1 — Network/Firewall:** firewalld `mailserver` zone, `drop` default policy, explicit port allowlist, rate-limit rich rules.

**Layer 2 — Service:** Postfix (SMTP), Dovecot (IMAP/LMTP), Nginx (HTTPS), PHP-FPM, MariaDB running as dedicated system services.

**Layer 3 — Authentication:** PAM chain: `pam_unix.so` (password) → `pam_google_authenticator.so` (TOTP). Applied to SSH, Dovecot, and transitively to Roundcube via Dovecot IMAP.

**Layer 4 — Transport Security:** TLS 1.2+ mandatory on all ports; self-signed CA; DH parameters 2048-bit; HSTS enforced on web layer.

**Layer 5 — Monitoring/IPS:** Fail2ban reading logs from all services; SELinux enforcing with correct fcontext and boolean policies.

---

## 5. Functional Description

### 5.1 Mail Submission Flow

A sending client authenticates to Postfix on port 587 (SMTP Submission) using STARTTLS and SASL credentials. Postfix delegates SASL verification to Dovecot via the UNIX domain socket `/var/spool/postfix/private/auth`. Upon successful authentication, Postfix queues the message and delivers it locally via LMTP to Dovecot's LMTP socket, which writes the message to the recipient's Maildir.

### 5.2 Mail Retrieval Flow

A receiving client connects to Dovecot on port 993 (IMAPS). Dovecot invokes the PAM stack defined in `/etc/pam.d/dovecot`. PAM first verifies the system password via `pam_unix.so`, then challenges the user for a 6-digit TOTP code via `pam_google_authenticator.so`. The TOTP secret is read from `~/.google_authenticator`. Upon both factors passing, Dovecot grants access to the user's Maildir.

### 5.3 Webmail Flow

A browser accesses `https://mail.local`. Nginx terminates the TLS connection, enforces HSTS, and proxies the request to Roundcube via PHP-FPM over a UNIX socket. Roundcube presents a login form. Credentials are forwarded to Dovecot IMAP on port 993 using SSL; Dovecot's PAM authentication chain handles MFA. Outgoing mail is sent from Roundcube to Postfix on port 587 with STARTTLS.

### 5.4 SSH Administration Flow

An SSH client connects on port 22. The SSHD daemon is configured with `AuthenticationMethods keyboard-interactive:pam`. The PAM SSH stack (`/etc/pam.d/sshd`) first requests the password, then requests the TOTP code via `pam_google_authenticator.so`. Both factors must succeed for shell access to be granted.

---

## 6. Technical Implementation

### 6.1 Postfix Configuration

Postfix is configured as the primary MTA with the following design decisions:

- **Virtual transport via LMTP:** Postfix delegates final delivery to Dovecot via LMTP, avoiding the complexity of virtual mailbox maps while leveraging Dovecot's sieve and quota capabilities.
- **SASL via Dovecot socket:** `smtpd_sasl_type = dovecot` with `smtpd_sasl_path = private/auth` provides unified authentication management.
- **TLS mandatory on submission:** The submission service in `master.cf` overrides the global TLS setting to `encrypt`, forcing TLS on port 587.
- **Anti-relay restrictions:** `smtpd_recipient_restrictions` permits only authenticated users and local networks; all other relay is rejected.

Key parameters in `main.cf`:
```
smtpd_tls_security_level    = may
smtpd_tls_auth_only         = yes
smtpd_tls_protocols         = !SSLv2,!SSLv3,!TLSv1,!TLSv1.1
smtpd_sasl_auth_enable      = yes
smtpd_sasl_type             = dovecot
mailbox_transport           = lmtp:unix:private/dovecot-lmtp
```

### 6.2 Dovecot Configuration

Dovecot handles IMAP, POP3, LMTP, and authentication delegation:

- **PAM authentication driver:** `passdb { driver = pam }` enables the full PAM stack including TOTP.
- **Maildir format:** `mail_location = maildir:~/Maildir` provides per-message file storage, robust against corruption.
- **SSL required:** `ssl = required` with `ssl_min_protocol = TLSv1.2` enforces modern cipher suites.
- **LMTP socket:** Exposed to Postfix via `/var/spool/postfix/private/dovecot-lmtp` with postfix-owned permissions.
- **Auth socket for Postfix:** `/var/spool/postfix/private/auth` provides SASL delegation with mode 0660.

### 6.3 Nginx + Roundcube

Nginx serves exclusively HTTPS; the HTTP vhost performs a 301 permanent redirect to HTTPS. The SSL configuration implements:
- TLS 1.2 and 1.3 exclusively
- Forward secrecy via ECDHE/DHE cipher priority
- HSTS with `max-age=31536000`
- Security headers: X-Frame-Options DENY, X-Content-Type-Options nosniff, CSP

Roundcube connects to Dovecot IMAP using SSL (`ssl://mail.local:993`) and to Postfix SMTP using STARTTLS (`tls://mail.local:587`). Self-signed certificate verification is disabled on the server side (both endpoints share the same CA).

PHP-FPM runs in a dedicated pool `roundcube` owned by the `nginx` user, isolated from other web applications.

### 6.4 MariaDB

MariaDB stores Roundcube's operational data: user sessions, contact addresses, mail preferences, and identity settings. The database is initialized from Roundcube's `SQL/mysql.initial.sql` schema during deployment. The `roundcube` database user holds `ALL PRIVILEGES` on the `roundcube` database only.

### 6.5 Certificate Infrastructure

A local Certificate Authority is generated during deployment:

```
Local CA  →  signs  →  Server Certificate
            Subject: CN=mail.local
            SANs: DNS:mail.local, IP:192.168.x.x
            Validity: 825 days
            Key: RSA 4096-bit
```

The CA certificate is installed into Rocky Linux's system trust store (`/etc/pki/ca-trust/source/anchors/`), making it trusted by all system tools. Clients (browsers, Thunderbird) must manually import the CA certificate to avoid certificate warnings.

DH parameters (2048-bit) are generated for Perfect Forward Secrecy negotiation.

---

## 7. Security Strategy

### 7.1 Defense in Depth

The architecture implements four independent security layers:

| Layer | Mechanism | Threat Mitigated |
|-------|-----------|-----------------|
| Network | firewalld zone policy | Unauthorized port access |
| Host IPS | Fail2ban | Brute-force authentication |
| OS MAC | SELinux Enforcing | Privilege escalation, service compromise |
| Authentication | PAM MFA (TOTP) | Credential theft |
| Transport | TLS 1.2+ | Interception, eavesdropping |
| Kernel | sysctl hardening | Network-level attacks |

### 7.2 firewalld Configuration

The default zone is set to `drop` — all incoming packets are silently discarded unless they match an explicit rule in the `mailserver` zone. This approach is "deny-all, allow-explicit."

Rich rules implement per-port rate limiting:
- SSH: 5 connections per minute maximum
- SMTP: 20 connections per minute maximum
- Submission: 20 connections per minute maximum

### 7.3 Fail2ban Jails

Active jails monitor log files for authentication failure patterns:

| Jail | Log Source | Threshold | Ban Duration |
|------|-----------|-----------|-------------|
| sshd | /var/log/secure | 3 failures | 2 hours |
| postfix-sasl | /var/log/maillog | 3 failures | 1 hour |
| dovecot | /var/log/dovecot.log | 3 failures | 1 hour |
| roundcube-auth | /var/log/roundcube/ | 5 failures | 1 hour |
| nginx-http-auth | /var/log/nginx/ | 6 failures | default |

Ban action integrates with firewalld via `firewalld-rich-rules` action, inserting rich rules that drop all traffic from the banned IP.

### 7.4 SELinux Policy

SELinux operates in `Enforcing` mode with targeted policy. Custom adjustments:
- Boolean `httpd_can_sendmail=1`: Allows PHP/Nginx to invoke sendmail
- Boolean `httpd_can_network_connect=1`: Allows PHP to connect to Dovecot IMAP
- File context `httpd_sys_rw_content_t` on Roundcube `temp/` and `logs/`
- Port context corrections for submission (587), SMTPS (465), IMAPS (993)

### 7.5 Kernel Hardening (sysctl)

Selected parameters applied via `/etc/sysctl.d/99-mailserver-hardening.conf`:
- `net.ipv4.conf.all.rp_filter=1`: Reverse path filtering (anti-spoofing)
- `net.ipv4.tcp_syncookies=1`: SYN flood protection
- `kernel.randomize_va_space=2`: Full ASLR
- `kernel.dmesg_restrict=1`: Restrict kernel log access
- `net.ipv4.conf.all.accept_redirects=0`: No ICMP redirect acceptance

---

## 8. MFA Integration

### 8.1 TOTP Standard

The Time-based One-Time Password (TOTP) algorithm is defined in RFC 6238. It generates a 6-digit code derived from a shared secret and the current Unix timestamp (30-second window). The formula is:

```
TOTP(K, T) = HOTP(K, T) mod 10^Digit
where T = floor(CurrentTime / 30)
```

### 8.2 PAM Integration

The Linux Pluggable Authentication Module (PAM) framework provides a modular authentication pipeline. The deployment configures two PAM files:

**`/etc/pam.d/sshd`** — SSH authentication chain:
1. `pam_google_authenticator.so` — Prompts for TOTP code, validates against `~/.google_authenticator`
2. `pam_unix.so` (via `password-auth`) — Validates system password

The `forward_pass` option passes the user's password to the next module without re-prompting when both factors are required.

**`/etc/pam.d/dovecot`** — IMAP/POP3 authentication chain:
1. `pam_google_authenticator.so` — TOTP verification
2. `pam_unix.so` — Shadow password verification

### 8.3 Secret Provisioning

During deployment, each demo user receives a provisioned TOTP secret:
- Secret generated: 20 bytes of cryptographic randomness, Base32-encoded
- Stored at: `~/.google_authenticator` (mode 400, user-owned)
- 5 one-time emergency scratch codes generated
- QR code PNG generated for mobile app enrollment (`/root/mfa-qrcodes/`)

### 8.4 User Enrollment

Users enroll in one of two ways:
1. **Mobile App (Google Authenticator / Authy / FreeOTP):** Scan the QR code PNG from `/root/mfa-qrcodes/`
2. **Manual Entry:** Input the Base32 secret directly into any TOTP-compatible application

### 8.5 MFA Bypass Control

- `nullok` parameter: Allows login without TOTP if `~/.google_authenticator` does not exist (provisioning grace period)
- `DISALLOW_REUSE` flag: Prevents replay of a used code within its 30-second window
- `RATE_LIMIT 3 30`: Limits to 3 TOTP attempts per 30 seconds

---

## 9. Network Configuration

### 9.1 VMware Network Setup

| Parameter | Value |
|-----------|-------|
| Hypervisor | VMware Workstation Pro |
| Network Mode | Bridged Adapter |
| Server IP | 192.168.1.100 (static, configurable) |
| Subnet Mask | 255.255.255.0 |
| Gateway | 192.168.1.1 |
| DNS | 8.8.8.8, 1.1.1.1 |

Bridged mode places the VM on the same Layer 2 network as the physical host, enabling direct reachability from any host on the subnet without NAT port forwarding.

### 9.2 Static IP Configuration (NetworkManager)

```bash
nmcli con mod eth0 ipv4.addresses 192.168.1.100/24
nmcli con mod eth0 ipv4.gateway 192.168.1.1
nmcli con mod eth0 ipv4.dns "8.8.8.8 1.1.1.1"
nmcli con mod eth0 ipv4.method manual
nmcli con up eth0
```

### 9.3 Name Resolution

Add to client `/etc/hosts` (Linux/macOS) or `C:\Windows\System32\drivers\etc\hosts` (Windows):
```
192.168.1.100  mail.local
```

### 9.4 Port Reference

| Port | Service | Protocol | Encryption |
|------|---------|----------|-----------|
| 22 | SSH | TCP | N/A + PAM MFA |
| 25 | SMTP | TCP | STARTTLS |
| 80 | HTTP redirect | TCP | None (→ 443) |
| 143 | IMAP | TCP | STARTTLS |
| 443 | HTTPS (Roundcube) | TCP | TLS 1.2+ |
| 465 | SMTPS | TCP | TLS Wrapper |
| 587 | SMTP Submission | TCP | STARTTLS mandatory |
| 993 | IMAPS | TCP | TLS mandatory |
| 995 | POP3S | TCP | TLS mandatory |

---

## 10. Deployment Methodology

### 10.1 Prerequisites

- Rocky Linux 10 minimal installation completed
- Root access available
- Network connectivity (for package installation)
- Project files transferred to VM (SCP/USB/shared folder)

### 10.2 File Transfer to VM

```bash
# From host machine
scp -r mail-server-project/ root@192.168.1.100:/root/

# Or via VMware shared folder, then on VM:
cp -r /mnt/hgfs/shared/mail-server-project /root/
```

### 10.3 Execution

```bash
cd /root/mail-server-project
chmod +x deploy.sh scripts/*.sh
sudo bash deploy.sh --domain mail.local --ip 192.168.1.100
```

### 10.4 Deployment Phases

| Phase | Script | Duration (approx.) |
|-------|--------|-------------------|
| 01 | install.sh | 3–8 minutes |
| 02 | ssl_setup.sh | 1–2 minutes |
| 03 | configure_mail.sh | < 1 minute |
| 04 | setup_roundcube.sh | < 1 minute |
| 05 | setup_mfa.sh | < 1 minute |
| 06 | firewall_setup.sh | < 1 minute |
| 07 | system_hardening.sh | < 1 minute |
| 08 | create_demo_user.sh | < 1 minute |
| 09 | start_services.sh | 1–2 minutes |
| **Total** | — | **~10–15 minutes** |

### 10.5 Post-Deployment

```bash
# Verify all services
systemctl status postfix dovecot nginx mariadb php-fpm fail2ban

# Test SMTP
echo "Test mail" | mail -s "Test" alice@mail.local

# Check listening ports
ss -tlnp | grep -E ':(22|25|80|443|587|993)'

# View MFA secrets
cat /root/mfa-qrcodes/alice_mfa_info.txt
```

---

## 11. Testing Procedures

### 11.1 TLS Verification

```bash
# Test Postfix STARTTLS
openssl s_client -starttls smtp -connect mail.local:587

# Test Dovecot IMAPS
openssl s_client -connect mail.local:993

# Test HTTPS
openssl s_client -connect mail.local:443

# Verify cipher suite
nmap --script ssl-enum-ciphers -p 443,587,993 mail.local
```

### 11.2 Authentication Tests

```bash
# Test IMAP login with TOTP
# (requires entering password + 6-digit TOTP code)
openssl s_client -connect mail.local:993 -quiet
# Type: a LOGIN alice@mail.local Alice@2025!<OTP>

# Test SSH MFA
ssh alice@mail.local
# Expects: Password prompt → TOTP prompt
```

### 11.3 Mail Delivery Test

```bash
# Send test mail from server
echo "Test delivery" | sendmail -v alice@mail.local

# Check mail queue
postqueue -p

# Check maillog
tail -f /var/log/maillog
```

### 11.4 Fail2ban Test

```bash
# Verify jails are active
fail2ban-client status

# Check specific jail
fail2ban-client status sshd

# Test ban (careful — run from alternate IP)
# Attempt 4 SSH failures → IP should be banned
fail2ban-client status sshd
```

### 11.5 SELinux Verification

```bash
# Confirm enforcing mode
getenforce

# Check for AVC denials
ausearch -m AVC -ts recent | audit2why

# View mail-related contexts
ls -Z /var/www/html/roundcube/config/
ls -Z /var/mail/vhosts/
```

### 11.6 Roundcube Webmail Test

1. Browser: `https://mail.local`
2. Accept self-signed certificate (or import CA)
3. Login: `alice` / `Alice@2025!` + TOTP code
4. Verify inbox shows pre-loaded demo emails
5. Compose email to `bob@mail.local`
6. Logout, login as `bob`, verify received email

---

## 12. Demonstration Scenario

### 12.1 Defense Presentation Order

**Step 1 — Architecture Overview (Diagrams)**
- Present `diagrams/architecture_diagrams.md` on projector
- Explain component interactions, security layers, and MFA flow

**Step 2 — Live System Demo — Webmail MFA**
```
Action: Open browser → https://mail.local
Show  : HTTPS padlock, self-signed CA, TLS certificate details
Action: Login as alice / Alice@2025! + <TOTP code from phone>
Show  : Two-factor prompt sequence
Show  : Inbox with pre-loaded demo emails
Action: Compose email to bob@mail.local, send
```

**Step 3 — SSH MFA Demo**
```
Action: Open terminal → ssh alice@mail.local
Show  : Two prompts (password → TOTP code)
Show  : /etc/motd system banner
Command: systemctl status postfix dovecot nginx
Command: tail -20 /var/log/maillog
```

**Step 4 — Thunderbird Client Setup**
```
Account settings:
  Email: alice@mail.local
  IMAP:  mail.local:993  SSL/TLS
  SMTP:  mail.local:587  STARTTLS
  Auth:  Normal password (Dovecot handles PAM/TOTP)
Show: Email received from webmail test
```

**Step 5 — Security Features**
```
Command: fail2ban-client status sshd
Command: firewall-cmd --zone=mailserver --list-all
Command: getenforce
Command: openssl s_client -connect mail.local:443 (show cipher)
Command: ausearch -m AVC -ts recent
```

**Step 6 — Log Analysis**
```
Command: tail -30 /var/log/maillog          # Mail transactions
Command: tail -20 /var/log/dovecot.log      # IMAP authentication
Command: tail -20 /var/log/nginx/roundcube-access.log  # Web access
Command: fail2ban-client get sshd banlist   # Banned IPs
```

### 12.2 Jury Questions — Prepared Answers

**Q: Why PAM instead of a dedicated MFA service?**
A: PAM is the standard Linux authentication framework, ensuring MFA applies uniformly across SSH, IMAP, and any PAM-aware service. It requires no additional network service, reducing attack surface.

**Q: Why self-signed CA instead of Let's Encrypt?**
A: The mail server operates on `mail.local` — a non-public domain. Let's Encrypt requires public DNS validation. A local CA is the correct solution for lab/internal environments and demonstrates PKI fundamentals.

**Q: How is the TOTP code validated without internet access?**
A: TOTP is a time-based algorithm. Both the server and the authenticator app share the same secret key and compute the same code from the current Unix timestamp. No network communication is required.

**Q: What happens if Fail2ban bans a legitimate user?**
A: `fail2ban-client set sshd unbanip <IP>` immediately removes the ban. Additionally, SSH scratch codes can be used as emergency access if TOTP device is lost.

---

## 13. Troubleshooting

### 13.1 Services Won't Start

```bash
# Detailed service status
journalctl -u postfix -n 50 --no-pager
journalctl -u dovecot -n 50 --no-pager
journalctl -u nginx -n 50 --no-pager

# Test configuration syntax
postfix check
dovecot -n
nginx -t
```

### 13.2 Mail Delivery Failures

```bash
# Check mail queue
postqueue -p
postqueue -f  # Flush queue

# Test LMTP socket
ls -la /var/spool/postfix/private/dovecot-lmtp

# Check Dovecot socket ownership
ls -la /var/spool/postfix/private/auth
```

### 13.3 SELinux Blocking Services

```bash
# Put SELinux in permissive temporarily for diagnosis
setenforce 0

# Check denials
ausearch -m AVC | audit2why
ausearch -m AVC | audit2allow -M local_mail
semodule -i local_mail.pp

# Re-enable enforcing
setenforce 1
```

### 13.4 MFA Not Prompting

```bash
# Verify PAM module installed
ls /usr/lib64/security/pam_google_authenticator.so

# Verify .google_authenticator exists for user
ls -la /home/alice/.google_authenticator
cat /home/alice/.google_authenticator

# Verify sshd PAM configuration
grep -i pam /etc/ssh/sshd_config
grep UsePAM /etc/ssh/sshd_config
```

### 13.5 Roundcube Connection Error

```bash
# Check PHP-FPM socket
ls /run/php-fpm/roundcube.sock

# Check Nginx can reach PHP-FPM
nginx -t

# Check Roundcube config
cat /var/www/html/roundcube/config/config.inc.php | grep -i host

# Check MariaDB
mysql -u roundcube -p roundcube -e "SHOW TABLES;"

# Check Roundcube logs
tail -30 /var/log/roundcube/errors.log
```

### 13.6 Firewall Blocking Connections

```bash
# List all active rules
firewall-cmd --zone=mailserver --list-all

# Test connectivity
telnet mail.local 587
openssl s_client -connect mail.local:993

# Temporarily disable for testing
systemctl stop firewalld
# (test)
systemctl start firewalld
```

### 13.7 Certificate Errors in Browser

```bash
# Export CA certificate for browser import
cat /etc/ssl/local-ca/ca.crt

# Verify certificate chain
openssl verify -CAfile /etc/ssl/local-ca/ca.crt \
  /etc/ssl/mailserver/server.crt

# Client: Import ca.crt to browser trusted CAs
# Firefox: Settings → Certificates → Import
# Chrome: Settings → Security → Manage Certificates → Import
```

---

## 14. Conclusion

This project demonstrates the successful implementation of a complete, production-ready secure Linux mail server infrastructure on Rocky Linux 10. The deployment achieves all stated objectives:

- **Full mail functionality** — SMTP, IMAP, POP3, and webmail operating correctly
- **Multi-Factor Authentication** — TOTP enforced on SSH, IMAP, and webmail access points
- **Transport security** — TLS 1.2+ mandatory across all service endpoints
- **Automated deployment** — Complete infrastructure provisioned by a single command
- **Boot persistence** — `mail-stack.service` systemd unit ensures automatic recovery
- **Defense in depth** — Four independent security layers (firewall, IPS, MAC, MFA)

The architecture demonstrates that enterprise-grade security controls are achievable on open-source Linux without proprietary components. The PAM framework provides a particularly elegant solution by enabling uniform MFA enforcement across disparate services through a single configuration point.

The project has practical applications in small and medium enterprise environments where a self-hosted mail infrastructure is required without the operational complexity of commercial solutions.

---

## 15. Future Improvements

| Improvement | Description | Priority |
|-------------|-------------|---------|
| DKIM Signing | Implement OpenDKIM for outbound mail authentication | High |
| SPF Records | Add SPF DNS records for anti-spoofing | High |
| DMARC Policy | Configure DMARC reporting and enforcement | High |
| Let's Encrypt | Automate TLS certificate renewal via ACME | Medium |
| Rspamd | Deploy advanced spam filtering | Medium |
| Backup MX | Add secondary MX with failover | Medium |
| LDAP/AD Auth | Replace PAM shadow with LDAP/Active Directory | Medium |
| Hardware TOTP | Evaluate FIDO2/WebAuthn as TOTP replacement | Low |
| Monitoring | Integrate Prometheus + Grafana for service metrics | Low |
| Clustering | Deploy active-passive HA pair with Pacemaker | Low |

---

## Appendix A — File Inventory

```
mail-server-project/
├── deploy.sh                        # ONE-command entry point
├── scripts/
│   ├── install.sh                   # Package installation
│   ├── ssl_setup.sh                 # Certificate generation
│   ├── configure_mail.sh            # Postfix + Dovecot
│   ├── setup_roundcube.sh           # Roundcube + Nginx + MariaDB
│   ├── setup_mfa.sh                 # PAM + Google Authenticator
│   ├── firewall_setup.sh            # firewalld zones and rules
│   ├── system_hardening.sh          # Fail2ban + SELinux + sysctl
│   ├── create_demo_user.sh          # Demo user provisioning
│   └── start_services.sh            # Systemd enablement
├── diagrams/
│   └── architecture_diagrams.md     # All ASCII diagrams
├── report/
│   └── engineering_report.md        # This document
└── docs/
    ├── README.md                    # Quick reference
    ├── thunderbird_setup.md         # Client config guide
    └── VERIFICATION.md              # Test commands
```

## Appendix B — Quick Reference Commands

```bash
# Service management
systemctl status mail-stack
mail-stack-start.sh / mail-stack-stop.sh

# Log monitoring (real-time)
tail -f /var/log/maillog                    # SMTP
tail -f /var/log/dovecot.log               # IMAP
tail -f /var/log/nginx/roundcube-access.log # Web
tail -f /var/log/fail2ban.log              # IPS

# Security status
fail2ban-client status
firewall-cmd --zone=mailserver --list-all
getenforce
ausearch -m AVC -ts recent

# MFA management
cat /root/mfa-qrcodes/alice_mfa_info.txt   # Alice's TOTP info
cat /root/mfa-qrcodes/bob_mfa_info.txt     # Bob's TOTP info

# Certificate info
openssl x509 -in /etc/ssl/mailserver/server.crt -noout -text

# Mail test
echo "Hello" | mail -s "Test" alice@mail.local
postqueue -p
```

---

*Document generated for engineering project defense — Rocky Linux 10 Secure Mail Server with MFA*
