# =============================================================================
# DIAGRAMS — Secure Linux Mail Server Infrastructure with MFA
# Engineering Project — Rocky Linux 10
# =============================================================================

---

## DIAGRAM 1 — Functional Flow Diagram

### ASCII Version

```
╔══════════════════════════════════════════════════════════════════════════════╗
║                   SECURE MAIL SERVER — FUNCTIONAL FLOW                     ║
╚══════════════════════════════════════════════════════════════════════════════╝

  ┌──────────────┐     ┌──────────────┐     ┌──────────────┐
  │  BROWSER     │     │ THUNDERBIRD  │     │  SSH CLIENT  │
  │  (HTTPS/443) │     │ IMAPS/SMTPS  │     │  (Port 22)   │
  └──────┬───────┘     └──────┬───────┘     └──────┬───────┘
         │                    │                     │
         │  ① HTTPS Request   │  ② Mail Client      │  ③ SSH Conn
         ▼                    ▼                     ▼
  ┌──────────────────────────────────────────────────────────┐
  │                   NETWORK LAYER                          │
  │   firewalld (Zones: drop/mailserver)                     │
  │   Ports: 443 / 587,993 / 22           Rate Limiting      │
  └──────────────────────┬───────────────────────────────────┘
         │               │                     │
         ▼               ▼                     ▼
  ┌─────────────┐  ┌──────────────┐   ┌────────────────┐
  │   NGINX     │  │   POSTFIX    │   │   SSHD + PAM   │
  │  (HTTPS/443)│  │  (SMTP/587)  │   │  (Port 22)     │
  │  TLS 1.2+  │  │  STARTTLS    │   │  Keyboard-Int. │
  └──────┬──────┘  └──────┬───────┘   └───────┬────────┘
         │                │                    │
         ▼                ▼                    ▼
  ┌─────────────┐  ┌──────────────┐   ┌────────────────────────────┐
  │  ROUNDCUBE  │  │   DOVECOT    │   │      PAM STACK             │
  │  PHP-FPM    │  │  IMAP/LMTP  │   │  ┌──────────────────────┐  │
  │  Webmail UI │  │  (IMAPS/993) │   │  │ 1. pam_unix.so       │  │
  └──────┬──────┘  └──────┬───────┘   │  │    (password check)  │  │
         │                │           │  ├──────────────────────┤  │
         ▼                ▼           │  │ 2. pam_google_auth   │  │
  ┌─────────────────────────────┐     │  │    (TOTP/OTP check)  │  │
  │      AUTHENTICATION         │     │  └──────────────────────┘  │
  │  ┌────────────────────────┐ │     └────────────────────────────┘
  │  │  Step 1: Username +    │ │                  │
  │  │          Password      │ │                  │ MFA Pass/Fail
  │  ├────────────────────────┤ │                  ▼
  │  │  Step 2: TOTP Code     │ │     ┌────────────────────────┐
  │  │  (6-digit, 30-sec)     │ │     │  ACCESS GRANTED / DENIED│
  │  └────────────────────────┘ │     └────────────────────────┘
  └─────────────────────────────┘
         │
         ▼
  ┌─────────────────────────────────────────────────────────┐
  │                   MAIL DELIVERY                         │
  │                                                         │
  │  Sender → SMTP(587) → Postfix → Dovecot LMTP →         │
  │  Maildir(/home/USER/Maildir/) → IMAP Retrieval →       │
  │  Roundcube Display / Thunderbird Sync                  │
  └─────────────────────────────────────────────────────────┘
         │
         ▼
  ┌─────────────────────────────────────────────────────────┐
  │                 SECURITY LAYER                          │
  │                                                         │
  │  ┌───────────┐  ┌──────────┐  ┌──────────┐            │
  │  │ Fail2ban  │  │ SELinux  │  │   TLS    │            │
  │  │ (brute    │  │(enforce) │  │  (1.2+)  │            │
  │  │  force)   │  │          │  │          │            │
  │  └───────────┘  └──────────┘  └──────────┘            │
  └─────────────────────────────────────────────────────────┘
```

---

## DIAGRAM 2 — Technical Architecture Diagram

### ASCII Version

```
╔══════════════════════════════════════════════════════════════════════════════╗
║              TECHNICAL ARCHITECTURE — SECURE MAIL SERVER                   ║
╚══════════════════════════════════════════════════════════════════════════════╝

                        ┌──────────────────────────────┐
                        │     EXTERNAL CLIENTS          │
                        │  [Browser]  [Thunderbird]  [SSH]│
                        └──────────┬───────────────────┘
                                   │ Physical Network
                                   │ VMware Bridged Adapter
                                   ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                         ROCKY LINUX 10 VM                                   │
│                         IP: 192.168.x.x (Static)                            │
│                                                                              │
│ ┌──────────────────────────────────────────────────────────────────────────┐ │
│ │                        NETWORK LAYER                                     │ │
│ │  firewalld                                                               │ │
│ │  Zone: mailserver (drop default)                                         │ │
│ │  ┌────────┬────────┬────────┬────────┬────────┬────────┬────────┐        │ │
│ │  │ 22/TCP │ 80/TCP │443/TCP │587/TCP │465/TCP │993/TCP │995/TCP │        │ │
│ │  │  SSH   │ HTTP   │ HTTPS  │SUBMIT  │ SMTPS  │ IMAPS  │ POP3S  │        │ │
│ │  └────────┴────────┴────────┴────────┴────────┴────────┴────────┘        │ │
│ │  Rate Limiting per port | Rich Rules | fail2ban ban injection             │ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
│ ┌─────────────────────────┐  ┌───────────────────────────────────────────┐  │
│ │   WEB LAYER (Port 443)  │  │        MAIL LAYER                         │  │
│ │                         │  │                                           │  │
│ │  ┌─────────────────┐    │  │  ┌────────────────┐  ┌─────────────────┐  │  │
│ │  │   NGINX         │    │  │  │    POSTFIX      │  │    DOVECOT      │  │  │
│ │  │  Reverse Proxy  │    │  │  │   SMTP/MTA      │  │  IMAP/POP3/LMTP │  │  │
│ │  │  TLS 1.2/1.3   │    │  │  │  Port: 25,587   │  │  Port: 143,993  │  │  │
│ │  │  HSTS Headers   │    │  │  │  SASL Auth      │  │  SSL/TLS        │  │  │
│ │  └────────┬────────┘    │  │  │  TLS Enforced   │  │  PAM Auth       │  │  │
│ │           │             │  │  └────────┬────────┘  └────────┬────────┘  │  │
│ │  ┌────────▼────────┐    │  │           │                    │           │  │
│ │  │   PHP-FPM 8.2   │    │  │           └────────────────────┘           │  │
│ │  │   (UNIX socket) │    │  │                    │ LMTP                  │  │
│ │  └────────┬────────┘    │  │                    ▼                       │  │
│ │           │             │  │  ┌────────────────────────────────────────┐ │  │
│ │  ┌────────▼────────┐    │  │  │          MAILDIR STORAGE               │ │  │
│ │  │  ROUNDCUBE 1.6  │    │  │  │  /home/alice/Maildir/{cur,new,tmp}     │ │  │
│ │  │  Webmail        │────│──│──│  /home/bob/Maildir/{cur,new,tmp}       │ │  │
│ │  │  IMAP/SMTP UI   │    │  │  └────────────────────────────────────────┘ │  │
│ │  └─────────────────┘    │  └───────────────────────────────────────────┘  │
│ └─────────────────────────┘                                                  │
│                                                                              │
│ ┌──────────────────────────────────────────────────────────────────────────┐ │
│ │                    AUTHENTICATION LAYER                                  │ │
│ │                                                                          │ │
│ │  SSH Login       IMAP Login       Webmail Login                          │ │
│ │  ┌───────────┐   ┌──────────────┐  ┌──────────────────────────────────┐  │ │
│ │  │ SSHD      │   │ Dovecot PAM  │  │ Roundcube → Dovecot IMAP         │  │ │
│ │  │ KbdInt    │   │ pam_unix.so  │  │ Username/Password + TOTP         │  │ │
│ │  └─────┬─────┘   └──────┬───────┘  └──────────────────────────────────┘  │ │
│ │        │                │                                                 │ │
│ │        ▼                ▼                                                 │ │
│ │  ┌──────────────────────────────────────────────────────────────────┐    │ │
│ │  │            PAM STACK  (/etc/pam.d/sshd , /etc/pam.d/dovecot)    │    │ │
│ │  │  [1] pam_unix.so          → Verify system password              │    │ │
│ │  │  [2] pam_google_authen.so → Verify TOTP 6-digit code            │    │ │
│ │  │      └─ Secret: /home/USER/.google_authenticator               │    │ │
│ │  │      └─ Algorithm: TOTP / SHA1 / 30-second window              │    │ │
│ │  └──────────────────────────────────────────────────────────────────┘    │ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
│ ┌──────────────────────────────────────────────────────────────────────────┐ │
│ │                     SECURITY LAYER                                       │ │
│ │  ┌──────────────┐  ┌──────────────┐  ┌────────────────┐  ┌───────────┐  │ │
│ │  │  Fail2ban    │  │   SELinux    │  │  TLS/SSL Certs │  │  Sysctl   │  │ │
│ │  │  - sshd jail │  │  Enforcing  │  │  Local CA      │  │  Hardened │  │ │
│ │  │  - postfix   │  │  httpd bools│  │  server.crt    │  │  TCP/IP   │  │ │
│ │  │  - dovecot   │  │  port ctxts │  │  dhparam.pem   │  │  SYN     │  │ │
│ │  │  - nginx     │  │  fcontext   │  │  chain.crt     │  │  cookies  │  │ │
│ │  └──────────────┘  └──────────────┘  └────────────────┘  └───────────┘  │ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
│ ┌──────────────────────────────────────────────────────────────────────────┐ │
│ │                     DATA LAYER                                           │ │
│ │  ┌──────────────────────────────┐  ┌───────────────────────────────────┐ │ │
│ │  │  MariaDB                     │  │  Logging                          │ │ │
│ │  │  DB: roundcube               │  │  /var/log/maillog      (Postfix)  │ │ │
│ │  │  User sessions, contacts     │  │  /var/log/dovecot.log  (IMAP)    │ │ │
│ │  │  address book, settings      │  │  /var/log/nginx/*.log  (Web)      │ │ │
│ │  └──────────────────────────────┘  │  /var/log/fail2ban.log (Security) │ │ │
│ │                                    └───────────────────────────────────┘ │ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## DIAGRAM 3 — MFA Authentication Flow Detail

```
  CLIENT                   SERVER                    PAM STACK
    │                         │                          │
    │  ① SSH Connect          │                          │
    │ ─────────────────────►  │                          │
    │                         │  Trigger PAM             │
    │                         │ ──────────────────────►  │
    │                         │                          │
    │  ② Prompt: Password     │                          │
    │ ◄─────────────────────  │                          │
    │                         │                          │
    │  ③ Enter password       │                          │
    │ ─────────────────────►  │  pam_unix.so verify      │
    │                         │ ──────────────────────►  │
    │                         │  ◄── PASS/FAIL ──────── │
    │                         │                          │
    │  ④ Prompt: OTP Code     │  (if pass)               │
    │ ◄─────────────────────  │                          │
    │                         │                          │
    │  ⑤ Enter 6-digit TOTP  │                          │
    │ ─────────────────────►  │  pam_google_auth verify  │
    │                         │ ──────────────────────►  │
    │                         │  Compare against         │
    │                         │  ~/.google_authenticator │
    │                         │  (TOTP/SHA1/30s window)  │
    │                         │  ◄── PASS/FAIL ──────── │
    │                         │                          │
    │  ⑥ Shell / Access       │  (both factors pass)     │
    │ ◄─────────────────────  │                          │
    │                         │                          │

  TOTP Secret Path: /home/USER/.google_authenticator
  Algorithm       : HMAC-SHA1
  Token Period    : 30 seconds
  Code Length     : 6 digits
  Scratch Codes   : 5 one-time emergency codes
```

---

## DIAGRAM 4 — Mail Flow Diagram

```
  ┌─────────────────────────────────────────────────────────────────────┐
  │                    COMPLETE MAIL FLOW                               │
  └─────────────────────────────────────────────────────────────────────┘

  SENDING (alice → bob):
  ─────────────────────
  alice (MUA/Thunderbird/Roundcube)
    │
    │  SMTP Submission port 587 (STARTTLS + SASL auth)
    ▼
  Postfix smtpd (submission)
    │  Verify: SASL auth (Dovecot unix socket /private/auth)
    │  Check:  Sender restrictions, recipient restrictions
    │  Apply:  TLS encryption
    ▼
  Postfix queue
    │
    │  LMTP delivery (unix:/private/dovecot-lmtp)
    ▼
  Dovecot LMTP
    │  Sieve filtering (if configured)
    ▼
  Maildir: /home/bob/Maildir/new/<timestamp.random>

  RETRIEVAL (bob reads mail):
  ──────────────────────────
  bob (MUA)
    │
    │  IMAPS port 993 (SSL/TLS)
    ▼
  Dovecot IMAP
    │  PAM authentication (password + TOTP)
    │  Authorization: bob can only access bob's Maildir
    ▼
  Maildir: /home/bob/Maildir/{cur,new}
    │
    │  IMAP FETCH (headers, body, attachments)
    ▼
  MUA displays email

  WEBMAIL FLOW (Roundcube):
  ─────────────────────────
  Browser
    │  HTTPS/443 (TLS 1.2+, HSTS)
    ▼
  Nginx (reverse proxy)
    │  fastcgi_pass → PHP-FPM (roundcube.sock)
    ▼
  Roundcube PHP
    │  Login: username + password → Dovecot IMAP (993)
    │  (MFA via PAM in Dovecot)
    │  Compose: SMTP → Postfix (587/STARTTLS)
    ▼
  MariaDB (sessions, address book, settings)
```

---

## DIAGRAM 5 — Network Port Map

```
  ┌────────────────────────────────────────────────────────────────────────┐
  │                    PORT REFERENCE TABLE                                │
  ├──────┬──────────┬──────────────────────────────┬──────────────────────┤
  │ Port │ Protocol │ Service                       │ Security             │
  ├──────┼──────────┼──────────────────────────────┼──────────────────────┤
  │  22  │ TCP      │ SSH (MFA enforced)            │ Password+TOTP+PAM   │
  │  25  │ TCP      │ SMTP (MTA-to-MTA)             │ STARTTLS             │
  │  80  │ TCP      │ HTTP (redirect only)          │ → 443 redirect       │
  │ 143  │ TCP      │ IMAP                          │ STARTTLS + PAM       │
  │ 443  │ TCP      │ HTTPS (Roundcube)             │ TLS 1.2+, HSTS       │
  │ 465  │ TCP      │ SMTPS (legacy SSL)            │ SSL Wrapper          │
  │ 587  │ TCP      │ SMTP Submission               │ STARTTLS + SASL      │
  │ 993  │ TCP      │ IMAPS                         │ SSL/TLS + PAM        │
  │ 995  │ TCP      │ POP3S                         │ SSL/TLS              │
  └──────┴──────────┴──────────────────────────────┴──────────────────────┘
```
