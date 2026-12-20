#!/bin/bash
###############################################################################
# PHASE 02: SSL/TLS Certificate Generation (Local CA + Server Cert)
###############################################################################
set -euo pipefail

# ── LOAD ENVIRONMENT VARIABLES ──────────────────────────────────────────
SSL_DIR="${SSL_DIR:-/etc/pki/tls/mailserver}"
DOMAIN="${DOMAIN:-mail.local}"
STATIC_IP="${STATIC_IP:-192.168.1.100}"

echo "[02] Creating SSL directory structure..."
mkdir -p "${SSL_DIR}"/{ca,server,clients}
chmod 700 "${SSL_DIR}"

# ─── LOCAL CERTIFICATE AUTHORITY ───────────────────────────────────────────
echo "[02] Generating Local Certificate Authority..."
cat > "${SSL_DIR}/ca/ca.cnf" << CAEOF
[req]
default_bits       = 4096
default_md         = sha256
prompt             = no
distinguished_name = ca_dn
x509_extensions    = v3_ca

[ca_dn]
C  = FR
ST = Ile-de-France
L  = Paris
O  = SecureMailServer CA
OU = Certificate Authority
CN = SecureMailServer Root CA

[v3_ca]
subjectKeyIdentifier   = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints       = critical, CA:TRUE, pathlen:0
keyUsage               = critical, digitalSignature, cRLSign, keyCertSign
CAEOF

openssl req -x509 -newkey rsa:4096 -nodes \
    -keyout "${SSL_DIR}/ca/ca.key" \
    -out "${SSL_DIR}/ca/ca.crt" \
    -days 3650 \
    -config "${SSL_DIR}/ca/ca.cnf"

chmod 600 "${SSL_DIR}/ca/ca.key"
echo "  ✓ CA certificate generated"

# ─── SERVER CERTIFICATE ───────────────────────────────────────────────────
echo "[02] Generating server certificate..."
cat > "${SSL_DIR}/server/server.cnf" << SRVEOF
[req]
default_bits       = 2048
default_md         = sha256
prompt             = no
distinguished_name = server_dn
req_extensions     = v3_req

[server_dn]
C  = FR
ST = Ile-de-France
L  = Paris
O  = SecureMailServer
OU = Mail Services
CN = ${DOMAIN}

[v3_req]
subjectAltName = @alt_names
keyUsage       = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth, clientAuth

[alt_names]
DNS.1 = ${DOMAIN}
DNS.2 = mail.local
DNS.3 = localhost
IP.1  = ${STATIC_IP}
IP.2  = 127.0.0.1
SRVEOF

cat > "${SSL_DIR}/server/v3_ext.cnf" << EXTEOF
authorityKeyIdentifier = keyid,issuer
basicConstraints       = CA:FALSE
keyUsage               = critical, digitalSignature, keyEncipherment
extendedKeyUsage       = serverAuth, clientAuth
subjectAltName         = @alt_names

[alt_names]
DNS.1 = ${DOMAIN}
DNS.2 = mail.local
DNS.3 = localhost
IP.1  = ${STATIC_IP}
IP.2  = 127.0.0.1
EXTEOF

# Generate server key
openssl genrsa -out "${SSL_DIR}/server/server.key" 2048
chmod 600 "${SSL_DIR}/server/server.key"

# Generate CSR
openssl req -new \
    -key "${SSL_DIR}/server/server.key" \
    -out "${SSL_DIR}/server/server.csr" \
    -config "${SSL_DIR}/server/server.cnf"

# Sign with CA
openssl x509 -req \
    -in "${SSL_DIR}/server/server.csr" \
    -CA "${SSL_DIR}/ca/ca.crt" \
    -CAkey "${SSL_DIR}/ca/ca.key" \
    -CAcreateserial \
    -out "${SSL_DIR}/server/server.crt" \
    -days 825 \
    -sha256 \
    -extfile "${SSL_DIR}/server/v3_ext.cnf"

echo "  ✓ Server certificate generated and signed by local CA"

# ─── CERTIFICATE CHAIN ───────────────────────────────────────────────────
cat "${SSL_DIR}/server/server.crt" "${SSL_DIR}/ca/ca.crt" > "${SSL_DIR}/server/fullchain.crt"
echo "  ✓ Certificate chain created"

# ─── DH PARAMETERS ───────────────────────────────────────────────────────
echo "[02] Generating Diffie-Hellman parameters (2048-bit)..."
openssl dhparam -out "${SSL_DIR}/server/dhparam.pem" 2048
echo "  ✓ DH parameters generated"

# ─── SET PERMISSIONS ─────────────────────────────────────────────────────
chown -R root:root "${SSL_DIR}"
chmod 644 "${SSL_DIR}/server/server.crt"
chmod 644 "${SSL_DIR}/server/fullchain.crt"
chmod 644 "${SSL_DIR}/ca/ca.crt"
chmod 600 "${SSL_DIR}/server/server.key"
chmod 600 "${SSL_DIR}/ca/ca.key"

# ─── INSTALL CA CERT AS TRUSTED ──────────────────────────────────────────
echo "[02] Installing CA certificate as system-trusted..."
cp "${SSL_DIR}/ca/ca.crt" /etc/pki/ca-trust/source/anchors/mailserver-ca.crt
update-ca-trust

# ─── VERIFY ──────────────────────────────────────────────────────────────
echo "[02] Verifying certificate chain..."
openssl verify -CAfile "${SSL_DIR}/ca/ca.crt" "${SSL_DIR}/server/server.crt"

echo "[02] Certificate details:"
openssl x509 -in "${SSL_DIR}/server/server.crt" -noout -subject -issuer -dates -ext subjectAltName

echo "[02] Phase 02 complete: SSL/TLS certificates ready."
