#!/bin/bash
###############################################################################
# PHASE 04: Roundcube Webmail Setup with MariaDB
###############################################################################
set -euo pipefail

# ── LOAD ENVIRONMENT VARIABLES ──────────────────────────────────────────
DB_ROOT_PASS="${DB_ROOT_PASS:-MariaDB@Root2026}"
DB_RC_USER="${DB_RC_USER:-roundcube}"
DB_RC_PASS="${DB_RC_PASS:-RoundCube@DB2026}"
DOMAIN="${DOMAIN:-mail.local}"
MAIL_DOMAIN="${MAIL_DOMAIN:-mail.local}"
SSL_DIR="${SSL_DIR:-/etc/pki/tls/mailserver}"
RC_VERSION="${RC_VERSION:-1.6.9}"

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ═══════════════════════════════════════════════════════════════════════════
# MARIADB SETUP
# ═══════════════════════════════════════════════════════════════════════════
echo "[04] Starting MariaDB..."
systemctl enable --now mariadb

echo "[04] Securing MariaDB..."
# Try with password first (re-run case), then without (fresh install)
if mysql -u root -p"${DB_ROOT_PASS}" -e "SELECT 1" &>/dev/null; then
    echo "  MariaDB root password already set, skipping secure step."
    MYSQL_ROOT_CMD="mysql -u root -p${DB_ROOT_PASS}"
else
    ${MYSQL_ROOT_CMD:=mysql -u root} << SQLSECURE
ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASS}';
DELETE FROM mysql.user WHERE User='';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
FLUSH PRIVILEGES;
SQLSECURE
    MYSQL_ROOT_CMD="mysql -u root -p${DB_ROOT_PASS}"
fi

echo "[04] Creating Roundcube database..."
${MYSQL_ROOT_CMD} << SQLRC
CREATE DATABASE IF NOT EXISTS roundcubemail CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
GRANT ALL PRIVILEGES ON roundcubemail.* TO '${DB_RC_USER}'@'localhost' IDENTIFIED BY '${DB_RC_PASS}';
FLUSH PRIVILEGES;
SQLRC
echo "  ✓ MariaDB configured"

# ═══════════════════════════════════════════════════════════════════════════
# ROUNDCUBE INSTALLATION
# ═══════════════════════════════════════════════════════════════════════════
if [[ -f /tmp/.roundcube_from_source ]] || [[ ! -d /usr/share/roundcubemail ]]; then
    echo "[04] Installing Roundcube from source..."
    cd /tmp
    wget -q "https://github.com/roundcube/roundcubemail/releases/download/${RC_VERSION}/roundcubemail-${RC_VERSION}-complete.tar.gz" \
        -O roundcubemail.tar.gz || {
        echo "[04] Trying alternative download..."
        wget -q "https://github.com/roundcube/roundcubemail/releases/download/1.6.9/roundcubemail-1.6.9-complete.tar.gz" \
            -O roundcubemail.tar.gz
    }
    tar xzf roundcubemail.tar.gz
    mv roundcubemail-*/  /usr/share/roundcubemail
    mkdir -p /etc/roundcubemail
    mkdir -p /var/log/roundcubemail
    mkdir -p /var/lib/roundcubemail/temp
    chown -R apache:apache /usr/share/roundcubemail
    chown -R apache:apache /var/log/roundcubemail
    chown -R apache:apache /var/lib/roundcubemail
    RC_FROM_SOURCE=1
else
    echo "[04] Roundcube installed from EPEL."
    RC_FROM_SOURCE=0
fi

# ── INITIALIZE ROUNDCUBE DATABASE ────────────────────────────────────────
echo "[04] Initializing Roundcube database schema..."
if [[ -f /usr/share/roundcubemail/SQL/mysql.initial.sql ]]; then
    mysql -u "${DB_RC_USER}" -p"${DB_RC_PASS}" roundcubemail < /usr/share/roundcubemail/SQL/mysql.initial.sql 2>/dev/null || {
        echo "[04] DB schema may already exist, continuing..."
    }
fi

# ═══════════════════════════════════════════════════════════════════════════
# ROUNDCUBE CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
echo "[04] Configuring Roundcube..."

DES_KEY=$(openssl rand -hex 12)

# Determine config path
if [[ -f /etc/roundcubemail/config.inc.php ]] || [[ -f /etc/roundcubemail/config.inc.php.sample ]]; then
    RC_CONFIG="/etc/roundcubemail/config.inc.php"
else
    RC_CONFIG="/usr/share/roundcubemail/config/config.inc.php"
fi

cat > "${RC_CONFIG}" << RCCONFIG
<?php
/***********************************************************************
 * ROUNDCUBE CONFIGURATION - Secure Mail Server
 ***********************************************************************/

// ── DATABASE ────────────────────────────────────────────────────────────
\$config['db_dsnw'] = 'mysql://${DB_RC_USER}:${DB_RC_PASS}@localhost/roundcubemail';

// ── IMAP ────────────────────────────────────────────────────────────────
\$config['imap_host'] = 'ssl://127.0.0.1:993';
\$config['imap_auth_type'] = 'LOGIN';

// ── SMTP ────────────────────────────────────────────────────────────────
\$config['smtp_host'] = 'tls://127.0.0.1:587';
\$config['smtp_user'] = '%u';
\$config['smtp_pass'] = '%p';
\$config['smtp_auth_type'] = 'LOGIN';
\$config['smtp_helo_host'] = '${DOMAIN}';

// ── SYSTEM ──────────────────────────────────────────────────────────────
\$config['product_name'] = 'Secure Mail Server';
\$config['des_key'] = '${DES_KEY}';
\$config['skin'] = 'elastic';
\$config['support_url'] = '';
\$config['log_dir'] = '/var/log/roundcubemail/';
\$config['temp_dir'] = '/var/lib/roundcubemail/temp/';

// ── PLUGINS ─────────────────────────────────────────────────────────────
\$config['plugins'] = array(
    'archive',
    'zipdownload',
    'managesieve',
    'twofactor_gauthenticator',
);

// ── DISPLAY ─────────────────────────────────────────────────────────────
\$config['language'] = 'en_US';
\$config['mail_domain'] = '${MAIL_DOMAIN}';
\$config['username_domain'] = '${MAIL_DOMAIN}';
\$config['default_charset'] = 'UTF-8';
\$config['date_format'] = 'Y-m-d';
\$config['draft_autosave'] = 120;
\$config['preview_pane'] = true;

// ── SECURITY ────────────────────────────────────────────────────────────
\$config['login_autocomplete'] = 0;
\$config['ip_check'] = true;
\$config['session_lifetime'] = 30;
\$config['password_charset'] = 'UTF-8';
\$config['sendmail_delay'] = 2;
\$config['max_message_size'] = '50M';
\$config['useragent'] = 'Secure Mail Server Webmail';
\$config['x_frame_options'] = 'sameorigin';

// ── SSL OPTIONS ─────────────────────────────────────────────────────────
\$config['imap_conn_options'] = array(
    'ssl' => array(
        'verify_peer'       => false,
        'verify_peer_name'  => false,
        'allow_self_signed' => true,
    ),
);
\$config['smtp_conn_options'] = array(
    'ssl' => array(
        'verify_peer'       => false,
        'verify_peer_name'  => false,
        'allow_self_signed' => true,
    ),
);
RCCONFIG

# Make symlink if config is in /etc
if [[ "${RC_CONFIG}" == "/etc/roundcubemail/config.inc.php" ]] && [[ -d /usr/share/roundcubemail/config ]]; then
    ln -sf /etc/roundcubemail/config.inc.php /usr/share/roundcubemail/config/config.inc.php 2>/dev/null || true
fi

echo "  ✓ Roundcube configuration written"

# ═══════════════════════════════════════════════════════════════════════════
# ROUNDCUBE 2FA PLUGIN
# ═══════════════════════════════════════════════════════════════════════════
echo "[04] Installing Roundcube 2FA plugin..."
PLUGIN_DIR="/usr/share/roundcubemail/plugins"
cd "${PLUGIN_DIR}"

if command -v git &>/dev/null; then
    git clone https://github.com/alexandregz/twofactor_gauthenticator.git 2>/dev/null || {
        echo "[04] Git clone failed, attempting manual download..."
        mkdir -p twofactor_gauthenticator
        wget -q "https://github.com/alexandregz/twofactor_gauthenticator/archive/refs/heads/master.zip" -O /tmp/2fa.zip
        cd /tmp && unzip -q 2fa.zip
        cp -r twofactor_gauthenticator-master/* "${PLUGIN_DIR}/twofactor_gauthenticator/"
    }
else
    mkdir -p twofactor_gauthenticator
    wget -q "https://github.com/alexandregz/twofactor_gauthenticator/archive/refs/heads/master.zip" -O /tmp/2fa.zip
    cd /tmp && unzip -q 2fa.zip
    cp -r twofactor_gauthenticator-master/* "${PLUGIN_DIR}/twofactor_gauthenticator/"
fi

# Plugin config
if [[ -f "${PLUGIN_DIR}/twofactor_gauthenticator/config.inc.php.dist" ]]; then
    cp "${PLUGIN_DIR}/twofactor_gauthenticator/config.inc.php.dist" \
       "${PLUGIN_DIR}/twofactor_gauthenticator/config.inc.php"
fi

# Create plugin config if not exists
cat > "${PLUGIN_DIR}/twofactor_gauthenticator/config.inc.php" << 'TWOFA_CONFIG'
<?php
$config['twofactor_gauthenticator_activate'] = true;
$config['twofactor_gauthenticator_lock'] = false;
$config['force_enrollment_users'] = array();
$config['whitelist'] = array();
$config['allow_save_device_30days'] = true;
$config['twofactor_formfield_as_password'] = false;
$config['twofactor_pref_encrypt'] = false;
$config['enable_fail_logs'] = true;
TWOFA_CONFIG

chown -R apache:apache "${PLUGIN_DIR}/twofactor_gauthenticator"
echo "  ✓ 2FA plugin installed"

# ═══════════════════════════════════════════════════════════════════════════
# APACHE VIRTUAL HOST FOR ROUNDCUBE
# ═══════════════════════════════════════════════════════════════════════════
echo "[04] Configuring Apache for Roundcube..."

cat > /etc/httpd/conf.d/roundcubemail.conf << 'RCAPACHE'
# ═══════════════════════════════════════════════════════════════════════════
# ROUNDCUBE APACHE CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
Alias /roundcubemail /usr/share/roundcubemail/public_html

<Directory /usr/share/roundcubemail/public_html>
    Options -Indexes
    AllowOverride All
    Require all granted

    <IfModule mod_headers.c>
        Header always set X-Content-Type-Options "nosniff"
        Header always set X-Frame-Options "SAMEORIGIN"
        Header always set X-XSS-Protection "1; mode=block"
        Header always set Referrer-Policy "strict-origin-when-cross-origin"
    </IfModule>
</Directory>

# Deny access to sensitive files
<Directory /usr/share/roundcubemail/config>
    Require all denied
</Directory>
<Directory /usr/share/roundcubemail/temp>
    Require all denied
</Directory>
<Directory /usr/share/roundcubemail/logs>
    Require all denied
</Directory>
<Directory /usr/share/roundcubemail/SQL>
    Require all denied
</Directory>
RCAPACHE

# Check if roundcube has public_html or uses root as docroot
if [[ ! -d /usr/share/roundcubemail/public_html ]]; then
    # Older/EPEL layout where document root is the package root
    sed -i 's|/usr/share/roundcubemail/public_html|/usr/share/roundcubemail|g' /etc/httpd/conf.d/roundcubemail.conf
fi

# ── APACHE SSL VIRTUAL HOST ─────────────────────────────────────────────
cat > /etc/httpd/conf.d/ssl-mailserver.conf << SSLVHOST
# ═══════════════════════════════════════════════════════════════════════════
# APACHE SSL VIRTUAL HOST - mail.local
# ═══════════════════════════════════════════════════════════════════════════
<VirtualHost *:443>
    ServerName ${DOMAIN}
    ServerAlias mail.local
    DocumentRoot /usr/share/roundcubemail

    SSLEngine on
    SSLCertificateFile    ${SSL_DIR}/server/fullchain.crt
    SSLCertificateKeyFile ${SSL_DIR}/server/server.key
    SSLCACertificateFile  ${SSL_DIR}/ca/ca.crt

    SSLProtocol           all -SSLv2 -SSLv3 -TLSv1 -TLSv1.1
    SSLCipherSuite        ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256
    SSLHonorCipherOrder   on

    <IfModule mod_headers.c>
        Header always set Strict-Transport-Security "max-age=31536000; includeSubDomains"
    </IfModule>

    # Redirect root to Roundcube
    RedirectMatch ^/$ /roundcubemail/

    ErrorLog  /var/log/httpd/mail-ssl-error.log
    CustomLog /var/log/httpd/mail-ssl-access.log combined
</VirtualHost>

# Force HTTPS redirect
<VirtualHost *:80>
    ServerName ${DOMAIN}
    ServerAlias mail.local
    RewriteEngine On
    RewriteRule ^(.*)$ https://%{HTTP_HOST}\$1 [R=301,L]
</VirtualHost>
SSLVHOST

# Enable rewrite module
if [[ ! -f /etc/httpd/conf.modules.d/00-rewrite.conf ]]; then
    echo "LoadModule rewrite_module modules/mod_rewrite.so" > /etc/httpd/conf.modules.d/00-rewrite.conf 2>/dev/null || true
fi

echo "  ✓ Apache configured for Roundcube"

# ═══════════════════════════════════════════════════════════════════════════
# PHP CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
echo "[04] Tuning PHP for Roundcube..."
PHP_INI=$(php --ini 2>/dev/null | grep "Loaded Configuration" | awk '{print $NF}')
if [[ -z "${PHP_INI}" ]] || [[ "${PHP_INI}" == "(none)" ]]; then
    PHP_INI="/etc/php.ini"
fi

# Create override for mail-specific settings
cat > /etc/php.d/99-mailserver.ini << 'PHPINI'
; ═══════════════════════════════════════════════════════════════════════════
; PHP Overrides for Secure Mail Server
; ═══════════════════════════════════════════════════════════════════════════
upload_max_filesize = 50M
post_max_size = 55M
memory_limit = 256M
max_execution_time = 300
date.timezone = "Europe/Paris"
session.cookie_secure = 1
session.cookie_httponly = 1
session.cookie_samesite = "Strict"
expose_php = Off
PHPINI

echo "  ✓ PHP configured"

# ═══════════════════════════════════════════════════════════════════════════
# SELINUX CONTEXTS
# ═══════════════════════════════════════════════════════════════════════════
echo "[04] Setting SELinux contexts..."
setsebool -P httpd_can_network_connect on 2>/dev/null || true
setsebool -P httpd_can_sendmail on 2>/dev/null || true
setsebool -P httpd_can_network_connect_db on 2>/dev/null || true

restorecon -Rv /usr/share/roundcubemail 2>/dev/null || true
restorecon -Rv /etc/roundcubemail 2>/dev/null || true
restorecon -Rv /var/log/roundcubemail 2>/dev/null || true
restorecon -Rv /var/lib/roundcubemail 2>/dev/null || true

# Allow httpd to write to roundcube logs and temp
semanage fcontext -a -t httpd_log_t "/var/log/roundcubemail(/.*)?" 2>/dev/null || true
semanage fcontext -a -t httpd_tmp_t "/var/lib/roundcubemail/temp(/.*)?" 2>/dev/null || true
restorecon -Rv /var/log/roundcubemail 2>/dev/null || true
restorecon -Rv /var/lib/roundcubemail 2>/dev/null || true

echo "  ✓ SELinux contexts applied"

echo "[04] Phase 04 complete: Roundcube webmail configured."
