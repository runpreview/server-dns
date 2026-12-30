#!/bin/bash
# ============================================================
# DNSTT Server Setup Script (Otomatik)
# Untuk Project SlipNet-DNSTT-SSH
# Compatible: Debian/Ubuntu amd64 & aarch64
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
# 1. Deteksi arsitektur & Install Go jika belum ada
# ============================================================
yellow "Deteksi arsitektur sistem..."
# Gunakan dpkg --print-architecture agar andal di Debian/Ubuntu cloud
ARCH_VARIANT=$(dpkg --print-architecture)
case "$ARCH_VARIANT" in
    amd64) ARCH_VARIANT="amd64" ;;
    arm64) ARCH_VARIANT="arm64" ;;
    *) red "Arsitektur $ARCH_VARIANT tidak didukung!"; exit 1 ;;
esac
yellow "Arsitektur terdeteksi (dpkg): $ARCH_VARIANT"

# Cek & install Go jika belum ada
if ! command -v go &>/dev/null; then
    yellow "Go tidak ditemukan, install Go..."
    apt-get update && apt-get install -y golang-go
fi

yellow "Pastikan binary dnstt-server sesuai arsitektur..."

# ============================================================
# 2. Compile binary dnstt-server dari source
# ============================================================
BIN_PATH="/usr/local/bin/dnstt-server"

if [ ! -x "$BIN_PATH" ]; then
    yellow "Compile dnstt-server dari source (aritektur $ARCH_VARIANT)..."
    cd /root/dnstt
    go build -o "$BIN_PATH" ./dnstt-server
    chmod +x "$BIN_PATH"
    yellow "Binary tercompile di $BIN_PATH (aritektur $ARCH_VARIANT)."
else
    yellow "Binary dnstt-server sudah ada di $BIN_PATH, lewati compile."
fi

# ============================================================
# 3. Otomatis generate key pair dnstt
# ============================================================
yellow "Setup key pair dnstt..."

KEY_DIR="/etc/dnstt"
PRIV_KEY="$KEY_DIR/server.key"
PUB_KEY="$KEY_DIR/server.pub"

mkdir -p "$KEY_DIR"

if [ ! -f "$PRIV_KEY" ] || [ ! -f "$PUB_KEY" ]; then
    yellow "Key pair belum ada, generate otomatis..."
    "$BIN_PATH" -gen-key -privkey-file "$PRIV_KEY" -pubkey-file "$PUB_KEY"
    yellow "Key pair dibuat di $KEY_DIR"
else
    yellow "Key pair sudah ada, lewati generate."
fi

# Baca public key otomatis
PUBKEY=$(cat "$PUB_KEY" | tr -d '\n')
yellow "Public key (64 hex): $PUBKEY"

# ============================================================
# 4. Setup Dropbear SSH (port 109)
# ============================================================
yellow "Setup Dropbear SSH (port 109)..."

# Generate kunci RSA Dropbear (kompatibel Debian)
dropbearkey -t rsa -f /etc/dropbear/dropbear_rsa_host_key -s 2048 2>/dev/null

# Buat user sshuser
if ! id "sshuser" >/dev/null 2>&1; then
    adduser --disabled-password --gecos "" sshuser 2>/dev/null || true
fi
echo "sshuser:123456" | chpasswd 2>/dev/null || true

# Aktifkan Dropbear
if command -v systemctl &>/dev/null; then
    systemctl enable dropbear 2>/dev/null || true
    systemctl start dropbear 2>/dev/null || true
    if ! systemctl is-active --quiet dropbear 2>/dev/null; then
        dropbear -E -p 109 -r /etc/dropbear/dropbear_rsa_host_key 2>/dev/null || \
        yellow "Catatan: Dropbear manual start gagal."
    fi
else
    dropbear -E -p 109 -r /etc/dropbear/dropbear_rsa_host_key 2>/dev/null || \
    yellow "Catatan: Dropbear start gagal (tidak ada systemctl)."
fi

yellow "Dropbear SSH aktif di port 109."

# ============================================================
# 5. Input Domain & Upstream
# ============================================================
yellow "Input parameter APK..."

read -p "Masukkan domain (contoh: vpn.mydns.me): " DNS_DOMAIN
DNS_DOMAIN=${DNS_DOMAIN:-vpn.mydns.me}

read -p "Masukkan upstream address (contoh: 127.0.0.1:109): " DNS_UPSTREAM
DNS_UPSTREAM=${DNS_UPSTREAM:-127.0.0.1:109}

# ============================================================
# 6. Setup Systemd Service (coba aktifkan)
# ============================================================
yellow "Setup systemd service..."

cat > /etc/systemd/system/dnstt.service <<EOF
[Unit]
Description=DNSTT Server
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/dnstt-server -udp=:53 -privkey-file /etc/dnstt/server.key $DNS_DOMAIN $DNS_UPSTREAM
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

if command -v systemctl &>/dev/null; then
    systemctl daemon-reload
    systemctl enable dnstt 2>/dev/null || true
    systemctl start dnstt 2>/dev/null || yellow "Catatan: systemctl start gagal (bisa dijalankan manual)."
fi

yellow "DNSTT server di-configurasi di port 53 (UDP)."

# ============================================================
# 7. Keluarkan Parameter Siap Copy ke APK
# ============================================================
V4_IP=$(hostname -I | awk '{print $1}' | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' || echo "127.0.0.1")

yellow "========================================"
yellow "INSTALASI SELESAI"
yellow "========================================"
yellow "Binary: /usr/local/bin/dnstt-server"
yellow "Folder key: /etc/dnstt"
yellow "Private key: /etc/dnstt/server.key"
yellow "Public key: $PUBKEY"
yellow "Dropbear SSH: active (port 109)"
yellow ""
yellow "Parameter BUAT DIISI di APK (TunnelConfig.java):"
yellow "  - Domain: $DNS_DOMAIN"
yellow "  - Pubkey: $PUBKEY (64 hex chars - sudah otomatis dibuat)"
yellow "  - Resolver: 8.8.8.8 (atau manual di APK)"
yellow "  - SSH Host: $V4_IP"
yellow "  - SSH Port: 109"
yellow "  - SSH User: sshuser"
yellow "  - SSH Password: 123456"
yellow "========================================"
yellow "Catatan:"
yellow "  - Key pair di-generate otomatis di server."
yellow "  - Jika systemd gagal (container), jalankan manual:"
yellow "    dnstt-server -udp=:53 -privkey-file /etc/dnstt/server.key domain.com 127.0.0.1:109 &"
yellow "========================================"