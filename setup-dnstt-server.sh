#!/bin/bash
# ============================================================
# DNSTT Server Setup Script (Otomatik Binary + Key)
# Untuk project SlipNet-DNSTT-SSH
# ============================================================
# Otomatis: cek binary, generate key, setup dropbear, service
# ============================================================
green() { echo -e "\033[0;32m${1}\033[0m"; }
red() { echo -e "\033[0;31m${1}\033[0m"; }
yellow() { echo -e "\033[0;33m${1}\033[0m"; }
NC='\033[0m'

# Cek root
if [ "$(id -u)" != "0" ]; then
    red "Harus dijalankan sebagai root! Exiting..."
    exit 1
fi

# ============================================================
# Path konfigurasi akurat
# ============================================================
BIN_PATH="/usr/local/bin/dnstt-server"
KEY_DIR="/etc/dnstt"
PRIV_KEY="$KEY_DIR/server.key"
PUB_KEY="$KEY_DIR/server.pub"
REPO_BIN_URL="https://raw.githubusercontent.com/runpreview/server-dns/main/dnstt-server"

# ============================================================
# 1. Cek & install binary dnstt-server
# ============================================================
if [ ! -x "$BIN_PATH" ]; then
    yellow "Binary dnstt-server not found at $BIN_PATH, downloading from repo..."
    mkdir -p /usr/local/bin
    curl -sL "$REPO_BIN_URL" -o "$BIN_PATH"
    chmod +x "$BIN_PATH"
    if [ ! -x "$BIN_PATH" ]; then
        red "Gagal download binary! Cek koneksi atau URL: $REPO_BIN_URL"
        exit 1
    fi
    yellow "Binary dnstt-server terinstall di $BIN_PATH"
else
    yellow "Binary dnstt-server sudah ada di $BIN_PATH, lewati download."
fi

# ============================================================
# 2. Otomatis generate key pair kalau belum ada
# ============================================================
yellow "Cek key pair dnstt..."

mkdir -p "$KEY_DIR"

if [ ! -f "$PRIV_KEY" ] || [ ! -f "$PUB_KEY" ]; then
    yellow "Key pair tidak lengkap, generate otomatis..."
    $BIN_PATH -gen-key -privkey-file "$PRIV_KEY" -pubkey-file "$PUB_KEY"
    yellow "Key pair dibuat di $KEY_DIR"
else
    yellow "Key pair sudah ada, lewati generate."
fi

# Baca public key untuk dipakai di config
PUBKEY=$(cat "$PUB_KEY" | tr -d '\n')
yellow "Public key: $PUBKEY"

# ============================================================
# 3. Prompt domain & upstream
# ============================================================
read -p "Masukkan domain (contoh: vpn.mydns.me): " DNS_DOMAIN
read -p "Masukkan upstream address (contoh: 127.0.0.1:109 atau IP:PORT): " DNS_UPSTREAM

if [ -z "$DNS_UPSTREAM" ]; then
    red "Upstream address wajib diisi! Exiting..."
    exit 1
fi

# ============================================================
# 4. Setup Dropbear SSH (port 109 sesuai request)
# ============================================================
yellow "Setup Dropbear SSH (port 109)..."

cat > /etc/default/dropbear <<EOF
NO_START=0
DROPBEAR_PORT=22
DROPBEAR_EXTRA_ARGS="-p 109"
DROPBEAR_RECEIVE=4096
DROPBEAR_MAXSESSIONS=4
EOF

# Generate kunci SSH jika belum ada
if [ ! -f /etc/dropbear/dropbear_rsa_host_key ]; then
    dropbearkey -t RSA -f /etc/dropbear/dropbear_rsa_host_key -s 2048
fi
if [ ! -f /etc/dropbear/dropbear_ecdsa_host_key ]; then
    dropbearkey -t ECDSA -f /etc/dropbear/dropbear_ecdsa_host_key -s 256
fi
if [ ! -f /etc/dropbear/dropbear_ed25519_host_key ]; then
    dropbearkey -t ED25519 -f /etc/dropbear/dropbear_ed25519_host_key
fi

read -p "Masukkan password untuk user ssh: " DB_PASS
echo "sshuser:$DB_PASS" | chpasswd

systemctl enable dropbear 2>/dev/null || true
systemctl start dropbear 2>/dev/null || true

yellow "Dropbear SSH aktif di port 109 (dan 22 default)."

# ============================================================
# 5. Setup systemd service untuk dnstt server
# ============================================================
yellow "Mulai dnstt server..."

cat > /etc/systemd/system/dnstt.service <<EOF
[Unit]
Description=DNSTT Server
After=network.target

[Service]
Type=simple
ExecStart=$BIN_PATH -udp=:53 -privkey-file $PRIV_KEY $DNS_DOMAIN $DNS_UPSTREAM
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable dnstt
systemctl start dnstt

yellow "DNSTT server sedang berjalan di port 53 (UDP)."

# ============================================================
# Selesai
# ============================================================
yellow "========================================"
yellow "INSTALASI SELESAI"
yellow "========================================"
yellow "Binary: $BIN_PATH"
yellow "Folder key: $KEY_DIR"
yellow "Private key: $PRIV_KEY"
yellow "Public key: $PUBKEY"
yellow "Dropbear SSH: active (port 109)"
yellow "DNSTT service: active"
yellow ""
yellow "Parameter buat diisi di APK (TunnelConfig.java):"
yellow "  - Domain: $DNS_DOMAIN"
yellow "  - Pubkey: $PUBKEY (64 hex chars - sudah otomatis dibuat)"
yellow "  - Resolver: 8.8.8.8 (atau manual di APK)"
yellow "  - SSH Host: $(hostname -I | awk '{print $1}')"
yellow "  - SSH Port: 109"
yellow "  - SSH User: sshuser"
yellow "  - SSH Password: $DB_PASS"
yellow "========================================"
yellow "Catatan: Key pair di-generate otomatis di server."
yellow "Jalankan ulang script kalau butuh key baru."
yellow "========================================"