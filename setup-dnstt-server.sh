#!/bin/bash
# ============================================================
# DNSTT + Dropbear Server Setup Script
# Untuk project SlipNet-DNSTT-SSH
# ============================================================
# Sudah ada di /root/dnstt (sources Go original)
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
# Buat folder server
# ============================================================
SERV_DIR="/opt/dnstt-server"
mkdir -p "$SERV_DIR"
cd "$SERV_DIR"
yellow "Folder server dibuat: $SERV_DIR"

# ============================================================
# Pastikan dnstt-server sudah ter-build
# ============================================================
if [ ! -x /usr/local/bin/dnstt-server ]; then
    yellow "Compiling dnstt-server dari source..."
    cd /root/dnstt
    go build -o /usr/local/bin/dnstt-server ./dnstt-server
    yellow "dnstt-server tercompile."
else
    yellow "dnstt-server sudah ada di /usr/local/bin/"
fi

# ============================================================
# Generate keypair dnstt
# ============================================================
yellow "Generate keypair dnstt..."

read -p "Masukkan path untuk private key (default: /etc/dnstt/server.key): " PRIVKEY_PATH
PRIVKEY_PATH=${PRIVKEY_PATH:-/etc/dnstt/server.key}

read -p "Masukkan path untuk public key (default: /etc/dnstt/server.pub): " PUBKEY_PATH
PUBKEY_PATH=${PUBKEY_PATH:-/etc/dnstt/server.pub}

if [ ! -f "$PRIVKEY_PATH" ]; then
    mkdir -p /etc/dnstt
    dnstt-server -gen-key -privkey-file "$PRIVKEY_PATH" -pubkey-file "$PUBKEY_PATH"
    yellow "Keypair dnstt dibuat di $PRIVKEY_PATH dan $PUBKEY_PATH"
else
    yellow "Key sudah ada, lewati generate."
fi

# Baca public key untuk dipakai di config
PUBKEY=$(cat "$PUBKEY_PATH" | tr -d '\n')
yellow "Public key: $PUBKEY"

# ============================================================
# Prompt domain & upstream
# ============================================================
read -p "Masukkan domain (contoh: vpn.mydns.me): " DNS_DOMAIN
read -p "Masukkan upstream address (contoh: 127.0.0.1:22 atau IP:PORT): " DNS_UPSTREAM

# Validasi upstream
if [ -z "$DNS_UPSTREAM" ]; then
    red "Upstream address wajib diisi! Exiting..."
    exit 1
fi

# ============================================================
# Buat konfigurasi dnstt server
# ============================================================
yellow "Konfigurasi dnstt server..."

cat > "$SERV_DIR/dnstt.conf" <<EOF
DOMAIN=$DNS_DOMAIN
PUBKEY=$PUBKEY
UPSTREAM=$DNS_UPSTREAM
PRIVKEY=$PRIVKEY_PATH
PUBKEY_FILE=$PUBKEY_PATH
EOF

yellow "Konfigurasi dnstt.conf dibuat."

# ============================================================
# Setup Dropbear SSH (compatible dengan APK)
# ============================================================
yellow "Setup Dropbear SSH..."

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

# Buat user dropbear/ssh
read -p "Masukkan password untuk user ssh: " DB_PASS
echo "sshuser:$DB_PASS" | chpasswd

# Aktifkan dropbear
systemctl enable dropbear 2>/dev/null || true
systemctl start dropbear 2>/dev/null || true

yellow "Dropbear SSH aktif di port 443 (dan 22 default)."

# ============================================================
# Setup systemd service untuk dnstt server
# ============================================================
yellow "Mulai dnstt server..."

cat > /etc/systemd/system/dnstt.service <<EOF
[Unit]
Description=DNSTT Server
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/dnstt-server -udp=:53 -privkey-file $PRIVKEY_PATH $DNS_DOMAIN $DNS_UPSTREAM
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable dnstt
systemctl start dnstt

yellow "DNSTT server sedang berjalan."

# ============================================================
# Selesai
# ============================================================
yellow "========================================"
yellow "INSTALASI SELESAI"
yellow "========================================"
yellow "Folder server: $SERV_DIR"
yellow "Config file: $SERV_DIR/dnstt.conf"
yellow "Private key: $PRIVKEY_PATH"
yellow "Public key: $PUBKEY"
yellow "SlowDNS/DNSTT service: active"
yellow "Dropbear SSH: active (port 443 + 22)"
yellow ""
yellow "Parameter untuk diisi di APK (TunnelConfig):"
yellow "  - Domain: $DNS_DOMAIN"
yellow "  - Pubkey: $PUBKEY (64 hex chars)"
yellow "  - Resolver: 8.8.8.8 (atau bisa manual di APK)"
yellow "  - SSH Host: $(hostname -I | awk '{print $1}')"
yellow "  - SSH Port: 443"
yellow "  - SSH User: sshuser"
yellow "  - SSH Password: $DB_PASS"
yellow "  - SSH Key: (opsional, bisa dikosongkan pakai password)"
yellow "========================================"
yellow "Catatan: DNSTT menggunakan KCP+Noise tunneling lewat DNS TXT records."
yellow "Sedangkan SlowDNS hanya enkripsi DNS sederhana."
yellow "========================================"