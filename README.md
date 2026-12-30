# server-dns
Repository untuk server DNSTT + SlowDNS project SlipNet-DNSTT-SSH.

## Isi Repository
- `setup-dnstt-server.sh` — Script otomatis install DNSTT server + Dropbear SSH (port 109)
- `setup-slowdns-server.sh` — Script otomatis install SlowDNS server + Dropbear SSH (port 443)
- `dnstt-server-amd64` — Binary ter-compile untuk amd64 (x86_64)
- `dnstt-server-arm64` — Binary ter-compile untuk arm64
- `opt/dnstt-server/` — Source asli Go dnstt

## Cara Instalasi

### 1. Jalankan script sesuai keinginan

**Untuk DNSTT (rekomendasi, KCP+Noise tunneling):**
```bash
bash setup-dnstt-server.sh
```
Akan muncul prompt:
- Domain DNS (contoh: `vpn.mydns.me`)
- Upstream address (contoh: `127.0.0.1:109`)
- Password user SSH

Setelah selesai:
- DNSTT server berjalan di port 53 (UDP)
- Dropbear SSH aktif di port **109**
- Key pair di-generate otomatis di `/etc/dnstt/` (server.key + server.pub)
- Public key siap diisi ke APK field `pubkey`

**Untuk SlowDNS (DNS tunneling sederhana):**
```bash
bash setup-slowdns-server.sh
```
Akan muncul prompt:
- Domain DNS
- Public key slowdns (64 hex)
- Resolver DNS (nameserver)

Setelah selesai:
- SlowDNS server berjalan di port 53 (UDP/TCP)
- Dropbear SSH aktif di port **443**

### 2. Parameter buat diisi di APK (`TunnelConfig.java`)

Setelah instalasi selesai, ambil nilai berikut masukin ke APK:

| Field APK | Dari hasil instalasi |
|---|---|
| `domain` | Domain yang dimasukin saat script tanam |
| `resolver` | Nameserver DNS (misal: `8.8.8.8` atau manual) |
| `pubkey` | Isi dari `/etc/dnstt/server.pub` (64 hex chars, otomatis dibuat) |
| `sshHost` | IP address VPS kamu (IPv4) |
| `sshPort` | `109` (jika DNSTT) atau `443` (jika SlowDNS) |
| `sshUser` | `sshuser` (DNSTT) atau `slowdns` (SlowDNS) |
| `sshPassword` | Password yang dimasukin saat instal |

### 3. Test koneksi
- Coba `ssh -p 109 sshuser@<IP-VPS>` (untuk DNSTT)
- Atau cek status service: `systemctl status dnstt` / `systemctl status slowdns`

## 4. Cara Instalasi Tanpa Git Clone (Pakai curl)

Bisa langsung download dan jalan dari GitHub tanpa perlu `git clone`:

### Untuk DNSTT (port 109):
```bash
bash <(curl -sSL https://raw.githubusercontent.com/runpreview/server-dns/main/setup-dnstt-server.sh)
```

### Untuk SlowDNS (port 443):
```bash
bash <(curl -sSL https://raw.githubusercontent.com/runpreview/server-dns/main/setup-slowdns-server.sh)
```

**Penjelasan perintah:**
- `curl -sSL` = *silent*, follow redirect, show error output
- `https://raw.githubusercontent.com/runpreview/server-dns/main/...` = ambil file dari branch `main` repo `runpreview/server-dns`
- `<(curl ...)` = jalankan hasil download langsung di `bash`

### Contoh manual (tanpa pipe ke bash):
```bash
# Download terlebih dahulu
curl -sSL https://raw.githubusercontent.com/runpreview/server-dns/main/setup-dnstt-server.sh -o setup-dnstt.sh

# Lalu baca isi sebelum jalan
nano setup-dnstt.sh

# Kalau sudah yakin, jalankan
bash setup-dnstt.sh
```

## 5. Code Copy Siap Pakai (Setelah Instalasi)

Setelah menjalankan script `setup-dnstt-server.sh`, berikut adalah **semua hasil yang bisa langsung dicopy** ke APK `TunnelConfig.java`. Silakan highlight dan copy seluruh konten di bawah ini:

```bash
# ==================== PARAMETER UNTUK APK TUNNELCONFIG ====================
# Domain (masukan saat instal)
DOMAIN="<isi-dengan-domain-anda>"

# Pubkey (64 hex chars - sudah otomatis dibuat di /etc/dnstt/server.pub)
PUBKEY="<isi-dengan-public-key-dari-output-script>"

# Resolver DNS (bisa diubah di APK, default 8.8.8.8)
RESOLVER="8.8.8.8"

# SSH Host (IP VPS - pastikan IPv4, bisa cek dengan: hostname -I | awk '{print $1}')
SSH_HOST="<isi-dengan-ip-vps>"

# SSH Port
SSH_PORT="109"

# SSH User
SSH_USER="sshuser"

# SSH Password
SSH_PASSWORD="123456"

# ==================== KETERANGAN ====================
# - Key pair sudah otomatis dibuat di /etc/dnstt/
#   - Private key: /etc/dnstt/server.key (jangan share!)
#   - Public key : /etc/dnstt/server.pub (masukin ke APK field pubkey)
# - Dropbear SSH aktif di port 109
# - DNSTT server berjalan di port 53 (UDP)
# - Akses SSH: ssh -p 109 sshuser@<IP-VPS>
#
# Contoh TunnelConfig.java field values:
#   domain       = "<isi-dengan-domain-anda>"
#   pubkey       = "<isi-dengan-public-key>"
#   sshHost      = "<isi-dengan-ip-vps>"
#   sshPort      = "109"
#   sshUser      = "sshuser"
#   sshPassword  = "123456"
# ==================== SELESAI ====================
```

## Catatan
- Public key (`server.pub`) bersifat **pasangan unik** dengan private key (`server.key`).
- Key ini hanya bisa dipakai di APK `SlipNet-DNSTT-SSH` yang sesuai.
- Buat APK lain butuh key baru yang sesuai dengan private key server APK tersebut.
- Script butuh **root** untuk install paket dan service.
- Key pair di-generate otomatis saat instalasi (tidak ada file key di repo).
- Kalau di container tanpa systemd, dnstt-server bisa dijalankan manual:
  ```bash
  dnstt-server -udp=:53 -privkey-file /etc/dnstt/server.key domain.com 127.0.0.1:109 &
  ```