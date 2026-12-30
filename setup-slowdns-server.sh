#!/bin/bash
# ============================================================
# SlowDNS + Dropbear Server Setup Script
# Untuk project SlipNet-DNSTT-SSH
# ============================================================
# Cetak warna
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
# Update & install dependencies
# ============================================================
yellow "Update sistem & install paket..."
apt update && apt upgrade -y
apt install -y wget curl git unzip zip rsync dropbear python3

# ============================================================
# Buat folder server
# ============================================================
SERV_DIR="/opt/slowdns-server"
mkdir -p "$SERV_DIR"
cd "$SERV_DIR"
yellow "Folder server dibuat: $SERV_DIR"

# ============================================================
# Install SlowDNS server
# ============================================================
yellow "Download & install SlowDNS server..."
# Ambil versi terbaru slowdns (gunakan curl/wget ke repo official)
LATEST_SLOWDNS=$(curl -s "https://api.github.com/repos/slowdns/slowdns/releases/latest" | grep -oP '"tag_name": "\K(.*)(?=")' | head -1)
if [ -z "$LATEST_SLOWDNS" ]; then
    LATEST_SLOWDNS="0.9.0" # fallback
fi
yellow "Versi slowdns: $LATEST_SLOWDNS"

# Download slowdns server binary
wget -q "https://github.com/slowdns/slowdns/releases/download/$LATEST_SLOWDNS/slowdns-server-amd64-$LATEST_SLOWDNS.tar.zst" -O /tmp/slowdns.tar.zst || \
  wget -q "https://github.com/slowdns/slowdns/releases/download/$LATEST_SLOWDNS/slowdns-server-arm64-$LATEST_SLOWDNS.tar.zst" -O /tmp/slowdns.tar.zst

unzstd /tmp/slowdns.tar.zst 2>/dev/null || zstd -d /tmp/slowdns.tar.zst -o /tmp/slowdns.tar
tar -xf /tmp/slowdns.tar -C /tmp/
cp /tmp/slowdns-server /usr/local/bin/slowdns-server
chmod +x /usr/local/bin/slowdns-server
rm -f /tmp/slowdns.tar.zst /tmp/slowdns.tar

yellow "SlowDNS server terinstall."

# ============================================================
# Konfigurasi SlowDNS server
# ============================================================
yellow "Konfigurasi SlowDNS server..."

# Prompt input domain & pubkey (bisa diganti dengan otomatis/dari file)
read -p "Masukkan domain (contoh: vpn.mydns.me): " DNS_DOMAIN
read -p "Masukkan public key slowdns (64 hex chars): " DNS_PUBKEY
read -p "Masukkan resolver DNS (nameserver, contoh: 1.1.1.1 atau 8.8.8.8): " DNS_RESOLVER

# Buat konfig slowdns
cat > "$SERV_DIR/slowdns.conf" <<EOF
DOMAIN=$DNS_DOMAIN
PUBKEY=$DNS_PUBKEY
RESOLVER=$DNS_RESOLVER
LISTEN_UDP=0.0.0.0:53
LISTEN_TCP=0.0.0.0:53
EOF

yellow "Konfigurasi slowdns.conf dibuat."

# ============================================================
# Setup Dropbear SSH
# ============================================================
yellow "Setup Dropbear SSH..."

# Konfigurasi dropbear
cat > /etc/default/dropbear <<EOF
NO_START=0
DROPBEAR_PORT=22
DROPBEAR_EXTRA_ARGS="-p 443"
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

# Buat user slowdns dengan password dari config
read -p "Masukkan password untuk user slowdns: " DB_PASS
echo "slowdns:$DB_PASS" | chpasswd

# Aktifkan dropbear
systemctl enable dropbear 2>/dev/null || true
systemctl start dropbear 2>/dev/null || true

yellow "Dropbear SSH aktif di port 443 (dan 22 default)."

# ============================================================
# Jalankan slowdns server
# ============================================================
yellow "Mulai slowdns server..."

# Buat systemd service untuk slowdns
cat > /etc/systemd/system/slowdns.service <<EOF
[Unit]
Description=SlowDNS Server
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/slowdns-server -udp=:53 -tcp=:53 -domain=$DNS_DOMAIN -pubkey=$DNS_PUBKEY -resolver=$DNS_RESOLVER
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable slowdns
systemctl start slowdns

yellow "SlowDNS server sedang berjalan."

# ============================================================
# Selesai
# ============================================================
yellow "========================================"
yellow "INSTALASI SELESAI"
yellow "========================================"
yellow "Folder server: $SERV_DIR"
yellow "Config file: $SERV_DIR/slowdns.conf"
yellow "SlowDNS service: active"
yellow "Dropbear SSH: active (port 443 + 22)"
yellow ""
yellow "Parameter untuk diisi di APK:"
yellow "  - Domain: $DNS_DOMAIN"
yellow "  - Public Key: $DNS_PUBKEY"
yellow "  - Resolver: $DNS_RESOLVER"
yellow "  - SSH Host: $(hostname -I | awk '{print $1}')"
yellow "  - SSH Port: 443"
yellow "  - SSH User: slowdns"
yellow "  - SSH Password: $DB_PASS"
yellow "========================================"