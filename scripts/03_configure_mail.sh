#!/bin/bash
###############################################################################
# PHASE 03: Postfix + Dovecot Configuration
###############################################################################
set -euo pipefail

# ── LOAD ENVIRONMENT VARIABLES ──────────────────────────────────────────
SSL_DIR="${SSL_DIR:-/etc/pki/tls/mailserver}"
DOMAIN="${DOMAIN:-mail.local}"
MAIL_DOMAIN="${MAIL_DOMAIN:-mail.local}"
DEMO_USER="${DEMO_USER:-mailuser}"

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ═══════════════════════════════════════════════════════════════════════════
# POSTFIX CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
echo "[03] Configuring Postfix..."

# Backup original
cp /etc/postfix/main.cf /etc/postfix/main.cf.bak.$(date +%s)
cp /etc/postfix/master.cf /etc/postfix/master.cf.bak.$(date +%s)

cat > /etc/postfix/main.cf << 'POSTFIX_MAIN'
# ═══════════════════════════════════════════════════════════════════════════
# POSTFIX MAIN CONFIGURATION - Secure Mail Server
# ═══════════════════════════════════════════════════════════════════════════

# ── IDENTITY ─────────────────────────────────────────────────────────────
smtpd_banner = $myhostname ESMTP (Secure Mail Server)
biff = no
append_dot_mydomain = no
readme_directory = no

myhostname = mail.local
mydomain = mail.local
myorigin = $mydomain
mydestination = $myhostname, localhost.$mydomain, localhost, $mydomain
mynetworks = 127.0.0.0/8, 192.168.1.0/24
inet_interfaces = all
inet_protocols = ipv4

# ── MAILBOX ──────────────────────────────────────────────────────────────
home_mailbox = Maildir/
mailbox_size_limit = 0
recipient_delimiter = +
message_size_limit = 52428800

# ── ALIAS MAPS (lmdb type - Rocky Linux 10 dropped Berkeley DB/hash) ────
alias_maps = lmdb:/etc/aliases
alias_database = lmdb:/etc/aliases

# ── TLS SERVER (inbound) ────────────────────────────────────────────────
smtpd_tls_cert_file = /etc/pki/tls/mailserver/server/fullchain.crt
smtpd_tls_key_file = /etc/pki/tls/mailserver/server/server.key
smtpd_tls_CAfile = /etc/pki/tls/mailserver/ca/ca.crt
smtpd_tls_dh1024_param_file = /etc/pki/tls/mailserver/server/dhparam.pem
smtpd_tls_security_level = may
smtpd_tls_auth_only = yes
smtpd_tls_loglevel = 1
smtpd_tls_received_header = yes
smtpd_tls_session_cache_timeout = 3600s
smtpd_tls_session_cache_database = btree:${data_directory}/smtpd_scache
smtpd_tls_mandatory_protocols = >=TLSv1.2
smtpd_tls_mandatory_ciphers = high
smtpd_tls_protocols = >=TLSv1.2

# ── TLS CLIENT (outbound) ───────────────────────────────────────────────
smtp_tls_security_level = may
smtp_tls_loglevel = 1
smtp_tls_session_cache_database = btree:${data_directory}/smtp_scache
smtp_tls_mandatory_protocols = >=TLSv1.2

# ── STRONG CIPHERS ──────────────────────────────────────────────────────
tls_high_cipherlist = ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256
tls_preempt_cipherlist = yes

# ── SASL AUTH ────────────────────────────────────────────────────────────
smtpd_sasl_type = dovecot
smtpd_sasl_path = private/auth
smtpd_sasl_auth_enable = yes
smtpd_sasl_security_options = noanonymous, noplaintext
smtpd_sasl_tls_security_options = noanonymous
smtpd_sasl_local_domain = $mydomain
broken_sasl_auth_clients = yes

# ── RESTRICTIONS ─────────────────────────────────────────────────────────
smtpd_helo_required = yes
smtpd_helo_restrictions =
    permit_mynetworks,
    reject_non_fqdn_helo_hostname,
    reject_invalid_helo_hostname,
    permit

smtpd_sender_restrictions =
    permit_mynetworks,
    reject_non_fqdn_sender,
    reject_unknown_sender_domain,
    permit

smtpd_recipient_restrictions =
    permit_mynetworks,
    permit_sasl_authenticated,
    reject_unauth_destination,
    reject_non_fqdn_recipient,
    reject_unknown_recipient_domain,
    permit

smtpd_relay_restrictions =
    permit_mynetworks,
    permit_sasl_authenticated,
    defer_unauth_destination

# ── COMPATIBILITY ───────────────────────────────────────────────────────
compatibility_level = 3.6

# ── LOGGING (use syslog, NOT maillog_file) ──────────────────────────────
# NOTE: Do NOT use "maillog_file = /var/log/postfix.log" as it causes
# permission issues with postlogd in chroot. Use default syslog instead.
# Logs go to /var/log/maillog via syslog/journald.
POSTFIX_MAIN

# ── MASTER.CF ────────────────────────────────────────────────────────────
cat > /etc/postfix/master.cf << 'POSTFIX_MASTER'
# ═══════════════════════════════════════════════════════════════════════════
# POSTFIX MASTER CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
# service     type  private unpriv  chroot  wakeup  maxproc command
smtp          inet  n       -       n       -       -       smtpd
submission    inet  n       -       n       -       -       smtpd
  -o syslog_name=postfix/submission
  -o smtpd_tls_security_level=encrypt
  -o smtpd_tls_wrappermode=no
  -o smtpd_sasl_auth_enable=yes
  -o smtpd_reject_unlisted_recipient=no
  -o smtpd_recipient_restrictions=permit_sasl_authenticated,reject
  -o milter_macro_daemon_name=ORIGINATING
smtps         inet  n       -       n       -       -       smtpd
  -o syslog_name=postfix/smtps
  -o smtpd_tls_wrappermode=yes
  -o smtpd_sasl_auth_enable=yes
  -o smtpd_reject_unlisted_recipient=no
  -o smtpd_recipient_restrictions=permit_sasl_authenticated,reject
  -o milter_macro_daemon_name=ORIGINATING
pickup        unix  n       -       n       60      1       pickup
cleanup       unix  n       -       n       -       0       cleanup
qmgr          unix  n       -       n       300     1       qmgr
tlsmgr        unix  -       -       n       1000?   1       tlsmgr
rewrite       unix  -       -       n       -       -       trivial-rewrite
bounce        unix  -       -       n       -       0       bounce
defer         unix  -       -       n       -       0       bounce
trace         unix  -       -       n       -       0       bounce
verify        unix  -       -       n       -       1       verify
flush         unix  n       -       n       1000?   0       flush
proxymap      unix  -       -       n       -       -       proxymap
proxywrite    unix  -       -       n       -       1       proxymap
smtp          unix  -       -       n       -       -       smtp
relay         unix  -       -       n       -       -       smtp
  -o syslog_name=postfix/$service_name
showq         unix  n       -       n       -       -       showq
error         unix  -       -       n       -       -       error
retry         unix  -       -       n       -       -       error
discard       unix  -       -       n       -       -       discard
local         unix  -       n       n       -       -       local
virtual       unix  -       n       n       -       -       virtual
lmtp          unix  -       -       n       -       -       lmtp
anvil         unix  -       -       n       -       1       anvil
scache        unix  -       -       n       -       1       scache
postlog       unix-dgram n  -       n       -       1       postlogd
POSTFIX_MASTER

# ── ALIASES ──────────────────────────────────────────────────────────────
# Make sure root alias is set
if ! grep -q "^root:" /etc/aliases; then
    echo "root: ${DEMO_USER}" >> /etc/aliases
fi

# Build alias database with lmdb (Rocky 10 default, no hash/BDB support)
postalias lmdb:/etc/aliases
echo "  ✓ Postfix configured"

# ═══════════════════════════════════════════════════════════════════════════
# DOVECOT CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
echo "[03] Configuring Dovecot..."

# Backup originals
cp -r /etc/dovecot /etc/dovecot.bak.$(date +%s) 2>/dev/null || true

# ── MAIN DOVECOT CONFIG ─────────────────────────────────────────────────
cat > /etc/dovecot/dovecot.conf << 'DOVECOT_MAIN'
# ═══════════════════════════════════════════════════════════════════════════
# DOVECOT MAIN CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
protocols = imap pop3 lmtp
listen = *, ::
login_greeting = Secure Mail Server ready.

# Include conf.d
!include conf.d/*.conf
DOVECOT_MAIN

# ── AUTH CONFIG ──────────────────────────────────────────────────────────
cat > /etc/dovecot/conf.d/10-auth.conf << 'DOVECOT_AUTH'
# ═══════════════════════════════════════════════════════════════════════════
# DOVECOT AUTHENTICATION CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
disable_plaintext_auth = yes
auth_mechanisms = plain login
auth_username_format = %Ln

!include auth-system.conf.ext
DOVECOT_AUTH

# ── MAIL LOCATION ────────────────────────────────────────────────────────
cat > /etc/dovecot/conf.d/10-mail.conf << 'DOVECOT_MAIL'
# ═══════════════════════════════════════════════════════════════════════════
# DOVECOT MAIL LOCATION
# ═══════════════════════════════════════════════════════════════════════════
mail_location = maildir:~/Maildir
namespace inbox {
  inbox = yes
  separator = /
  mailbox Drafts {
    auto = subscribe
    special_use = \Drafts
  }
  mailbox Junk {
    auto = subscribe
    special_use = \Junk
  }
  mailbox Trash {
    auto = subscribe
    special_use = \Trash
  }
  mailbox Sent {
    auto = subscribe
    special_use = \Sent
  }
  mailbox "Sent Messages" {
    special_use = \Sent
  }
  mailbox Archive {
    auto = subscribe
    special_use = \Archive
  }
}
mail_privileged_group = mail
first_valid_uid = 1000
DOVECOT_MAIL

# ── SSL CONFIG ───────────────────────────────────────────────────────────
cat > /etc/dovecot/conf.d/10-ssl.conf << DOVECOT_SSL
# ═══════════════════════════════════════════════════════════════════════════
# DOVECOT SSL/TLS CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
ssl = required
ssl_cert = <${SSL_DIR}/server/fullchain.crt
ssl_key = <${SSL_DIR}/server/server.key
ssl_ca = <${SSL_DIR}/ca/ca.crt
ssl_dh = <${SSL_DIR}/server/dhparam.pem
ssl_min_protocol = TLSv1.2
ssl_cipher_list = ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256
ssl_prefer_server_ciphers = yes
DOVECOT_SSL

# ── MASTER CONFIG (Postfix auth socket) ─────────────────────────────────
cat > /etc/dovecot/conf.d/10-master.conf << 'DOVECOT_MASTER'
# ═══════════════════════════════════════════════════════════════════════════
# DOVECOT MASTER PROCESS CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
service imap-login {
  inet_listener imap {
    port = 143
  }
  inet_listener imaps {
    port = 993
    ssl = yes
  }
}

service pop3-login {
  inet_listener pop3 {
    port = 110
  }
  inet_listener pop3s {
    port = 995
    ssl = yes
  }
}

service lmtp {
  unix_listener /var/spool/postfix/private/dovecot-lmtp {
    mode = 0600
    user = postfix
    group = postfix
  }
}

service auth {
  unix_listener /var/spool/postfix/private/auth {
    mode = 0660
    user = postfix
    group = postfix
  }
  unix_listener auth-userdb {
    mode = 0660
    user = dovecot
    group = dovecot
  }
  user = dovecot
}

service auth-worker {
  user = root
}

service stats {
  unix_listener stats-reader {
    user = dovecot
    group = dovecot
    mode = 0660
  }
  unix_listener stats-writer {
    user = dovecot
    group = dovecot
    mode = 0660
  }
}
DOVECOT_MASTER

# ── LOGGING ──────────────────────────────────────────────────────────────
cat > /etc/dovecot/conf.d/10-logging.conf << 'DOVECOT_LOG'
log_path = /var/log/dovecot.log
info_log_path = /var/log/dovecot-info.log
auth_verbose = yes
auth_verbose_passwords = sha1
mail_debug = no
DOVECOT_LOG

# ── CREATE LOG FILES ────────────────────────────────────────────────────
touch /var/log/dovecot.log /var/log/dovecot-info.log
chmod 644 /var/log/dovecot.log /var/log/dovecot-info.log

# ── CREATE MAILDIR FOR SKELETON ──────────────────────────────────────────
mkdir -p /etc/skel/Maildir/{new,cur,tmp}
chmod -R 700 /etc/skel/Maildir

echo "  ✓ Dovecot configured"

# ── POSTFIX CHECK ────────────────────────────────────────────────────────
echo "[03] Validating Postfix configuration..."
postfix check 2>&1 || echo "[03] WARNING: Postfix check reported warnings (may be normal before first start)"

echo "[03] Phase 03 complete: Postfix and Dovecot configured."
