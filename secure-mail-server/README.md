# Secure Linux Mail Server with Multi-Factor Authentication

## Target Platform
- **OS:** Rocky Linux 10
- **Hypervisor:** VMware Workstation Pro (Bridged Network)
- **Architecture:** x86_64

## Components
| Component | Role | Port(s) |
|-----------|------|---------|
| Postfix | SMTP Server | 25, 465, 587 |
| Dovecot | IMAP/POP3 Server | 143, 993, 995 |
| Roundcube | Webmail Interface | 443 (HTTPS) |
| Apache httpd | Web Server (SSL) | 80→443 |
| MariaDB | Roundcube Database | 3306 (local) |
| Google Authenticator | TOTP MFA | — |
| Fail2ban | Intrusion Prevention | — |
| firewalld | Firewall | — |

## Quick Deployment

```bash
# 1. Copy project to Rocky Linux 10 VM
scp -r secure-mail-server/ root@<VM_IP>:/root/

# 2. SSH into VM
ssh root@<VM_IP>

# 3. Deploy (one command)
cd /root/secure-mail-server
chmod +x deploy.sh scripts/*.sh
bash deploy.sh

# 4. Setup MFA QR code for demo user
su - mailuser -c 'google-authenticator -t -d -f -r 3 -R 30 -w 3'

# 5. On your workstation, add to /etc/hosts:
# 192.168.1.100  mail.local
```

## Default Credentials
| Account | Username | Password |
|---------|----------|----------|
| Demo User | mailuser | SecureMail@2026 |
| Test User | testuser | TestMail@2026 |
| MariaDB root | root | MariaDB@Root2026 |

## Access Points
| Service | URL/Address |
|---------|-------------|
| Webmail | https://mail.local/roundcubemail |
| IMAPS | mail.local:993 |
| SMTPS | mail.local:465 |
| Submission | mail.local:587 |
| SSH | mail.local:22 |

## MFA Architecture
```
┌────────────────────────────────────────────────────────┐
│                    MFA ENFORCEMENT                     │
├──────────────┬─────────────────────────────────────────┤
│ SSH Access   │ PAM password + Google Authenticator OTP │
│ Webmail      │ Password + Roundcube 2FA TOTP plugin    │
│ Thunderbird  │ Password over encrypted TLS (IMAPS/587) │
└──────────────┴─────────────────────────────────────────┘
```

## Network Configuration
```
┌─────────────────┐     ┌──────────────────────────────────┐
│  Host Machine   │     │  Rocky Linux 10 VM               │
│                 │     │  IP: 192.168.1.100               │
│  Browser ───────┼────→│  :443 (Apache+Roundcube)         │
│  Thunderbird ───┼────→│  :993 (Dovecot IMAPS)            │
│                 ├────→│  :587 (Postfix Submission)        │
│  SSH Client ────┼────→│  :22  (OpenSSH + MFA)            │
│                 │     │                                   │
│  VMware Bridged │     │  SELinux: Enforcing               │
│  Network Mode   │     │  Firewall: firewalld              │
└─────────────────┘     └──────────────────────────────────┘
```

## Project Structure
```
secure-mail-server/
├── deploy.sh                          # Master deployment (run this)
├── README.md
├── scripts/
│   ├── 01_install.sh                  # Package installation
│   ├── 02_ssl_setup.sh               # Certificate generation
│   ├── 03_configure_mail.sh          # Postfix + Dovecot
│   ├── 04_setup_roundcube.sh         # Webmail + MariaDB
│   ├── 05_setup_mfa.sh              # Google Authenticator + PAM
│   ├── 06_firewall_setup.sh         # firewalld rules
│   ├── 07_system_hardening.sh       # Fail2ban + kernel + SELinux
│   ├── 08_create_demo_user.sh       # Demo accounts
│   ├── 09_start_services.sh         # Enable + systemd
│   └── 10_verify.sh                 # Automated verification
└── docs/
    ├── VERIFICATION.md               # Test commands
    ├── TROUBLESHOOTING.md            # Problem resolution
    └── DEMO_SCENARIO.md             # Defense script
```

## Security Stack
- **TLS 1.2+** enforced on all services
- **Self-signed CA** with proper certificate chain
- **ECDHE + AES-GCM** cipher suites
- **DH parameters** (2048-bit)
- **Fail2ban** on SSH, SMTP, IMAP, Roundcube
- **SELinux enforcing** with custom policies
- **Kernel hardening** via sysctl
- **Root SSH disabled**
- **Firewall** with rate limiting

## Post-Deployment Status Check
```bash
sudo mailserver-status.sh
```
