#!/bin/bash
# ============================================================
# DNSTT Server Setup (Binary + Key + Dropbear)
# Untuk Project SlipNet-DNSTT-SSH
# Compatible: Debian/Ubuntu amd64 & arm64
# Tidak ada git clone, semua diunduh dari repo
# Key pair di-generate otomatis saat instalasi
# ============================================================

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

BIN_PATH="/usr/local/bin/dnstt-server"
KEY_DIR="/etc/dnstt"
PRIV_KEY="$KEY_DIR/server.key"
PUB_KEY="$KEY_DIR/server.pub"
REPO_RAW="https://raw.githubusercontent.com/runpreview/server-dns/main"

cek_root() {
    if [ "$(id -u)" != "0" ]; then
        echo -e "${RED}[!] Jalankan sebagai root (sudo).${NC}"
        exit 1
    fi
}

install_deps() {
    echo "[1] Install paket dasar (go, dropbear, curl, git, unzip)..."
    apt-get update -qq && apt-get install -y -qq golang-go dropbear curl git unzip >/dev/null 2>&1
    echo -e "${GREEN}    OK${NC}"
}

download_binary() {
    echo "[2] Unduh binary dnstt-server dari repo sesuai arsitektur..."

    # Deteksi arsitektur via dpkg (andalan Debian/Ubuntu)
    ARCH_VARIANT=$(dpkg --print-architecture)
    case "$ARCH_VARIANT" in
        amd64) BIN_FILE="dnstt-server-amd64" ;;
        arm64) BIN_FILE="dnstt-server-arm64" ;;
        *) echo -e "${RED}[X] Arsitektur $ARCH_VARIANT tidak didukung.${NC}"; exit 1 ;;
    esac
    echo -e "${GREEN}    Arsitektur: $ARCH_VARIANT -> $BIN_FILE${NC}"

    curl -sSL "$REPO_RAW/$BIN_FILE" -o "$BIN_PATH"
    chmod +x "$BIN_PATH"

    if [ ! -x "$BIN_PATH" ]; then
        echo -e "${RED}[X] Gagal unduh binary $BIN_FILE dari repo${NC}"
        exit 1
    fi
    echo -e "${GREEN}    Binary siap di $BIN_PATH ($ARCH_VARIANT)${NC}"
}

generate_key() {
    echo "[3] Generate keypair dnstt (otomatis)..."
    mkdir -p "$KEY_DIR"
    if [ ! -f "$PRIV_KEY" ] || [ ! -f "$PUB_KEY" ]; then
        "$BIN_PATH" -gen-key -privkey-file "$PRIV_KEY" -pubkey-file "$PUB_KEY" >/dev/null 2>&1
        echo -e "${GREEN}    Key pair baru dibuat di $KEY_DIR${NC}"
    else
        echo -e "${YELLOW}    Key pair sudah ada, lewati generate.${NC}"
    fi
    PUBKEY=$(cat "$PUB_KEY" | tr -d '\n')
    echo -e "${YELLOW}    Public key: $PUBKEY${NC}"
}

setup_dropbear() {
    echo "[4] Setup Dropbear SSH di port 109..."

    cat > /etc/default/dropbear <<EOF
NO_START=0
DROPBEAR_PORT=109
DROPBEAR_EXTRA_ARGS="-p 109"
DROPBEAR_RECEIVE=4096
DROPBEAR_MAXSESSIONS=4
EOF

    dropbearkey -t rsa -f /etc/dropbear/dropbear_rsa_host_key -s 2048 2>/dev/null || true

    if ! id "sshuser" >/dev/null 2>&1; then
        adduser --disabled-password --gecos "" sshuser 2>/dev/null || true
    fi
    echo "sshuser:123456" | chpasswd 2>/dev/null || true

    if command -v systemctl >/dev/null 2>&1 && systemctl list-unit-files 2>/dev/null | grep -q '^dropbear\.service'; then
        systemctl enable dropbear >/dev/null 2>&1 || true
        systemctl start dropbear >/dev/null 2>&1 || true
    fi

    if ! pgrep -x dropbear >/dev/null 2>&1; then
        dropbear -E -p 109 -r /etc/dropbear/dropbear_rsa_host_key 2>/dev/null || true
    fi

    echo -e "${GREEN}    Dropbear aktif di port 109${NC}"
}

setup_service() {
    echo "[5] Setup systemd service dnstt..."

    read -p "Masukkan domain (contoh: vpn.mydns.me): " DNS_DOMAIN
    DNS_DOMAIN=${DNS_DOMAIN:-vpn.mydns.me}

    read -p "Masukkan upstream address (contoh: 127.0.0.1:109): " DNS_UPSTREAM
    DNS_UPSTREAM=${DNS_UPSTREAM:-127.0.0.1:109}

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

    if command -v systemctl >/dev/null 2>&1; then
        systemctl daemon-reload
        systemctl enable dnstt >/dev/null 2>&1 || true
        systemctl start dnstt >/dev/null 2>&1 || echo -e "${RED}    Catatan: systemctl start gagal (container).${NC}"
    fi

    echo -e "${GREEN}    DNSTT service di port 53 (UDP)${NC}"
}

output_param() {
    V4_IP=$(hostname -I | awk '{print $1}' | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}' || echo "127.0.0.1")

    echo ""
    echo "=================================================="
    echo -e "${GREEN}   PEMASANGAN SELESAI${NC}"
    echo "=================================================="
    echo "Binary      : $BIN_PATH"
    echo "Key Dir     : $KEY_DIR"
    echo "Private Key : $PRIV_KEY"
    echo "Public Key  : $PUB_KEY"
    echo ""
    echo -e "${YELLOW}Parameter BUAT DIISI di APK (TunnelConfig.java):${NC}"
    echo "  - Domain       : $DNS_DOMAIN"
    echo "  - Pubkey       : $PUBKEY  (64 hex chars, otomatis dibuat)"
    echo "  - Resolver     : 8.8.8.8"
    echo "  - SSH Host     : $V4_IP"
    echo "  - SSH Port     : 109"
    echo "  - SSH User     : sshuser"
    echo "  - SSH Password : 123456"
    echo ""
    echo "Akses SSH: ssh -p 109 sshuser@$V4_IP"
    echo "=================================================="
}

main() {
    cek_root
    install_deps
    download_binary
    generate_key
    setup_dropbear
    setup_service
    output_param
}

main "$@"