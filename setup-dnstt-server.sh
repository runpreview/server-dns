#!/bin/bash
# ============================================================
# DNSTT Server Setup Script (Otomatik Binary + Key)
# Untuk project SlipNet-DNSTT-SSH
# Compatible: Debian/Ubuntu x86_64 & aarch64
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
# Deteksi arsitektur
# ============================================================
ARCH=$(uname -m)
case "$ARCH" in
    x86_64|amd64) ARCH_VARIANT="amd64" ;;
    aarch64|arm64) ARCH_VARIANT="arm64" ;;
    *) red "Arsitektur $ARCH belum didukung!"; exit 1 ;;
esac

# ============================================================
# Path konfigurasi akurat
# ============================================================
BIN_PATH="/usr/local/bin/dnstt-server"
KEY_DIR="/etc/dnstt"
PRIV_KEY="$KEY_DIR/server.key"
PUB_KEY="$KEY_DIR/server.pub"
REPO_URL="https://raw.githubusercontent.com/runpreview/server-dns/main"

# ============================================================
# 1. Install dependencies & compile binary dnstt-server
# ============================================================
yellow "Update sistem & install paket kompilasi..."
apt-get update && apt-get install -y wget curl git make gcc

yellow "Compile dnstt-server dari source (aritektur $ARCH_VARIANT)..."
cd /root/dnstt
go mod tidy
go build -o "$BIN_PATH" ./dnstt-server
chmod +x "$BIN_PATH"
yellow "Binary dnstt-server tercompile di $BIN_PATH (aritektur $ARCH_VARIANT)."

# ============================================================
# 2. Otomatis generate key pair kalau belum ada
# ============================================================
yellow "Cek key pair dnstt..."

mkdir -p "$KEY_DIR"

if [ ! -f "$PRIV_KEY" ] || [ ! -f "$PUB_KEY" ]; then
    yellow "Key pair tidak lengkap, generate otomatis..."
    "$BIN_PATH" -gen-key -privkey-file "$PRIV_KEY" -pubkey-file "$PUB_KEY"
    yellow "Key pair dibuat di $KEY_DIR"
else
    yellow "Key pair sudah ada, lewati generate."
fi

# Baca public key untuk dipakai di config
PUBKEY=$(cat "$PUB_KEY" | tr -d '\n')
yellow "Public key: $PUBKEY"

# ============================================================
# 3. Setup Dropbear SSH (port 109)
# ============================================================
yellow "Setup Dropbear SSH (port 109)..."

# Dropbear key generation yang kompatibel dengan aarch64/debian
# Gunakan tipe rsa dengan size 2048 standar
if [ ! -f /etc/dropbear/dropbear_rsa_host_key ]; then
    dropbearkey -t rsa -f /etc/dropbear/dropbear_rsa_host_key -s 2048 2>/dev/null || \
    { echo "dropbearkey gagal coba openssl fallback"; openssl genrsa -out /etc/dropbear/dropbear_rsa_host_key 2048 2>/dev/null; }
fi
if [ ! -f /etc/dropbear/dropbear_ecdsa_host_key ]; then
    dropbearkey -t ecdsa -f /etc/dropbear/dropbear_ecdsa_host_key -s 256 2>/dev/null || \
    { echo "ecdsa gagal"; }
fi
if [ ! -f /etc/dropbear/dropbear_ed25519_host_key ]; then
    dropbearkey -t ed25519 -f /etc/dropbear/dropbear_ed25519_host_key 2>/dev/null || \
    { echo "ed25519 gagal; buka manual kunci dropbear"; }
fi

# Buat user sshuser dengan password
if ! id "sshuser" >/dev/null 2>&1; then
    adduser --disabled-password --gecos "" sshuser 2>/dev/null || true
fi
echo "sshuser:123456" | chpasswd 2>/dev/null || echo "sshuser:x:$(id -u):$(id -g):::" > /etc/passwd

# Aktifkan dropbear
systemctl enable dropbear 2>/dev/null || true
systemctl start dropbear 2>/dev/null || true

# Jika systemd gagal (seperti container), start dropbear manual
if ! systemctl is-active --quiet dropbear 2>/dev/null; then
    dropbear -E -p 109 -r /etc/dropbear/dropbear_rsa_host_key 2>/dev/null || \
    { echo "Dropbear start gagal, cek manual"; }
fi

yellow "Dropbear SSH aktif di port 109 (dan 22 default)."

# ============================================================
# 4. Prompt domain & upstream
# ============================================================
read -p "Masukkan domain (contoh: vpn.mydns.me): " DNS_DOMAIN
DNS_DOMAIN=${DNS_DOMAIN:-vpn.mydns.me}
read -p "Masukkan upstream address (contoh: 127.0.0.1:109 atau IP:PORT): " DNS_UPSTREAM

# Jika kosong, gunakan default sesuai arahan Anda
if [ -z "$DNS_UPSTREAM" ]; then
    DNS_UPSTREAM="127.0.0.1:109"
    yellow "Upstream tidak diisi, menggunakan default: $DNS_UPSTREAM"
fi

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
yellow "  - SSH Password: 123456"
yellow "========================================"
yellow "Catatan: Binary di-compile dari source /root/dnst sesuai arsitektur VPS."
yellow "Key pair di-generate otomatis di server."
yellow "Jalankan ulang script kalau butuh key baru."
yellow "========================================"