# server-dns
Repository untuk server DNSTT + SlowDNS project SlipNet-DNSTT-SSH.

## Isi Repository
- `setup-dnstt-server.sh` — Script otomatis install DNSTT server + Dropbear SSH (port 109)
- `setup-slowdns-server.sh` — Script otomatis install SlowDNS server + Dropbear SSH (port 443)
- `dnstt-server` — Binary ter-compile dari source `/root/dnstt`
- `server.key` — Private key DNSTT (jangan share!)
- `server.pub` — Public key DNSTT (64 hex chars) — masukkan ke APK field `pubkey`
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
- Public key dihasilkan: `server.pub` — butuh diisi ke APK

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
| `pubkey` | Isi dari `server.pub` (64 hex chars) |
| `sshHost` | IP address VPS kamu |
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

## Catatan
- Public key (`server.pub`) bersifat **pasangan unik** dengan private key (`server.key`).
- Key ini hanya bisa dipakai di APK `SlipNet-DNSTT-SSH` yang sesuai.
- Buat APK lain butuh key baru yang sesuai dengan private key server APK tersebut.
- Script butuh **root** untuk install paket dan service.
- Kalau di container tanpa systemd, dnstt-server bisa dijalankan manual:
  ```bash
  dnstt-server -udp=:53 -privkey-file /etc/dnstt/server.key domain.com 127.0.0.1:109 &
  ```