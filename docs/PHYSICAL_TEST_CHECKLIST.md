# Checklist Uji Fisik — SaaS POS Retail (Android)

APK: `build/app/outputs/flutter-apk/app-release.apk` (varian `saasposretailflutter`,
applicationId `com.saaposretail.saapos`). Backend: 1 tenant demo ACTIVE
(mis. `asap_uji` di `saas:tenants-list`).

## Persiapan (5 menit)

1. Install APK di HP Android (12+ dan satu HP ≤11 bila ada).
2. Pastikan backend reachable dari HP (satu WiFi / domain publik).
3. Siapkan: akun owner tenant demo, 1 produk ber-barcode, printer thermal BLE.

## Alur uji (wajib lolos semua)

| # | Langkah | Harapan |
|---|---|---|
| 1 | Buka app → layar "Pilih Toko" | tampil kode toko + server |
| 2 | Isi kode salah → "Cek toko" | error jelas, tidak tersimpan |
| 3 | Isi kode benar → "Cek toko" | nama brand tampil hijau |
| 4 | "Simpan & lanjutkan" → login owner | masuk, outlet PUSAT |
| 5 | Scan barcode produk (kamera) | produk masuk keranjang |
| 6 | Checkout tunai | struk + jurnal backend OK |
| 7 | Matikan data → checkout → nyalakan | antre offline terkirim (`sync-batch`), tidak ganda |
| 8 | Cetak struk ke printer BLE | keluar penuh, logo tampil |
| 9 | Ganti toko (Pengaturan → Ganti) | katalog/order toko lama hilang, login toko baru |
| 10 | Suspend tenant di `/saas` → buka app | layar "Langganan toko tidak aktif", data utuh |

## Bukan blocker rilis staging

- Cetak fisik + scan device lama: catat hasil (lolos/gagal + tipe HP),
  jangan klaim "teruji semua device" sebelum minimal 2 tipe HP lolos.
- Keystore: APK ini debug-signed — keystore rilis disiapkan terpisah
  sebelum distribusi Play Store / link unduhan buyer.
