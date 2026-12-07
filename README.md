# YT Downloader (PowerShell TUI)

Aplikasi terminal interaktif berbasis Windows PowerShell untuk mengunduh video YouTube menjadi **MP4 (hingga 4K / 2160p)** atau **MP3** dengan pengecekan kompatibilitas kualitas link secara otomatis.

## Fitur Utama

- **Akses Cepat lewat `Windows + S`**: Setelah instalasi, cukup tekan `Windows + S`, ketik **`YT Downloader`**, lalu tekan Enter.
- **Tanpa Install Python Manual**: Installer otomatis menyiapkan `yt-dlp.exe`, `ffmpeg.exe`, `ffprobe.exe`, dan `deno.exe` di `%LOCALAPPDATA%\YTDownloader`.
- **Cek Kompatibilitas Otomatis**:
  - Mendeteksi resolusi tertinggi hingga terendah yang tersedia pada link (**4K 2160p**, **2K 1440p**, **1080p**, **720p**, **480p**, **360p**, **240p**, hingga **144p**, termasuk video Shorts vertikal).
  - Menampilkan detail FPS, codec video (`AV1`/`VP9`/`H.264`), HDR, serta estimasi ukuran file.
  - Menampilkan kualitas sumber audio asli (`Opus`/`AAC` kbps & Hz) beserta pilihan konversi **MP3** (`320 kbps`, `256 kbps`, `192 kbps`, `128 kbps`, dan `VBR V0`).
- **Batch Download (Banyak Link Sekaligus)**:
  - Bisa memasukkan banyak link sekaligus lewat clipboard multi-baris (`[V]`), tempel beberapa link sekaligus, satu per satu, atau impor dari file `.txt`.
  - Mendukung analisis kompatibilitas seluruh antrian terlebih dahulu lalu memilih kualitas seragam ataupun format berbeda per video.
- **Deteksi Clipboard Otomatis**: Jika 1 link YouTube ada di clipboard, cukup tekan `Enter` untuk Single Video; jika banyak link ada di clipboard, tekan `Enter` untuk langsung masuk Mode Batch.
- **Folder Simpan Fleksibel**: Default ke `Downloads\YTDownloader`, bisa diubah kapan saja via dialog Windows atau path manual (`[F]`).

## Cara Instalasi (Untuk Teman)

### Opsi 1: Kirim Folder Ringan (Online Install)
1. Kirim seluruh folder ini (tanpa `bin\`) ke PC teman (via ZIP / flashdisk).
2. Ekstrak folder, lalu **klik 2x `Install.bat`**.
3. Installer akan mengunduh komponen yang dibutuhkan secara otomatis dan membuat shortcut Start Menu (`Windows + S`) + Desktop.

### Opsi 2: Paket Offline Lengkap (Opsional)
1. Di PC yang terhubung internet, jalankan **`Build-OfflineBundle.bat`** terlebih dahulu untuk mengisi folder `bin\` dengan binary standalone (`yt-dlp.exe`, `ffmpeg.exe`, `ffprobe.exe`, `deno.exe`).
2. ZIP seluruh folder dan kirim ke teman.
3. Teman cukup ekstrak dan klik 2x **`Install.bat`** (langsung terpasang tanpa perlu mengunduh komponen lagi).

## Cara Uninstall

- Buka **Windows Settings -> Installed Apps -> YT Downloader -> Uninstall**, atau jalankan `%LOCALAPPDATA%\YTDownloader\Uninstall.bat`.
- Folder hasil download tidak ikut terhapus saat uninstall.
