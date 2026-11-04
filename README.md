# penyintas_app

Penyintas — Aplikasi manajemen keuangan untuk mahasiswa & pekerja perantau Indonesia.
Offline-first: semua data ditulis ke SQLite lokal lebih dulu, lalu disinkronkan ke Firestore.

## Status

Pemeriksaan terakhir: **4 November 2026** — Flutter 3.47.9 (Dart 3.13.7), Node.js 22.

| Pemeriksaan | Hasil |
|-------------|-------|
| `flutter test` | ✅ 2.051 test lulus (195 berkas test) |
| `npm test` di `functions/` | ✅ 22 test lulus |
| `flutter analyze` | ⚠️ 0 error, 2 warning `unawaited_return_in_try_block` (lihat [Catatan](#catatan--pekerjaan-terbuka)) |
| Rules test di `firestore-tests/` | 7 berkas (Firestore + Storage), dijalankan lewat Firebase Emulator |

- Versi aplikasi: `0.1.0+1`
- Skema database Drift: **v16**
- Bahasa: Indonesia & Inggris
- Mata uang: IDR

## Fitur yang sudah berjalan

- **Auth** — Daftar/masuk dengan email & password atau Google, verifikasi email, reset password, logout yang menghapus data lokal, hapus akun (dengan re-autentikasi)
- **Onboarding** — Profil (negara, kota, zona waktu) lalu wizard anggaran: pemasukan, pengeluaran tetap, dana darurat; draf tersimpan bila keluar di tengah jalan
- **Dashboard** — Saldo & anggaran hari ini, Days-to-Live, banner Survival Mode, tile bento (tagihan, konsistensi, tantangan); real-time stream
- **Transaksi** — Tambah, ubah, hapus, filter; kategori bawaan & kategori buatan sendiri
- **Anggaran** — Siklus anggaran berbasis hari gajian, limit per kategori, ring alokasi, kelola kategori
- **Tagihan** — Tagihan berulang, pengingat lokal, tandai lunas (otomatis jadi transaksi), "uang terikat" sampai gajian berikutnya
- **Target tabungan** — Buat target dan tautkan transaksi ke target
- **Konsistensi (streak)** — Tandai hari tanpa jajan, kalender konsistensi, pengingat malam
- **Tantangan mingguan** — Tantangan hemat per kategori yang dibuat di awal minggu, riwayat hasil, bisa dimatikan di Pengaturan
- **Laporan** — Laporan bulanan, diagram kategori & mingguan, insight AI, bagikan laporan sebagai gambar
- **Survival Mode** — Aktif saat anggaran menipis, dengan tips bertahan dari AI
- **Notifikasi** — Push FCM (peringatan anggaran, limit kategori, pengingat harian, pengingat gajian) dan pengingat lokal
- **Kunci aplikasi** — PIN + biometrik, layar privasi saat aplikasi di latar belakang
- **Pengaturan** — Tema (terang/gelap/sistem), bahasa, ekspor transaksi ke CSV, kirim masukan via email
- **Widget Android** — Widget layar utama (Kotlin) berisi Days-to-Live dan anggaran hari ini
- **Sync** — Antrean sinkronisasi (`SyncService` + `SyncDispatcher`) diproses saat online/login, aturan merge lintas perangkat

## Arsitektur

- Clean Architecture per fitur: `data/` → `domain/` → `presentation/` di `lib/features/<fitur>/`
- State management: `flutter_bloc` (BLoC & Cubit), DI dengan `get_it`, `Either` dari `dartz`, navigasi `go_router`
- Database lokal: Drift (SQLite) — `lib/core/database/app_database.dart`
- Firebase: Auth, Firestore, Storage, Messaging, App Check, Analytics, Crashlytics, Performance, Remote Config, Cloud Functions
- Terjemahan: `assets/translations/id.json` & `en.json`

```
lib/
  core/        # database, DI, routing, sync, theme, l10n, utils
  features/    # app_lock, auth, bills, budget, challenge, dashboard, goal,
               # notification, onboarding, preferences, profile, report,
               # settings, streak, survival, transaction
  widgets/     # widget umum lintas fitur
functions/     # Cloud Functions (Node.js)
firestore-tests/  # test security rules Firestore & Storage
test/          # unit, bloc, dan widget test
```

### Cloud Functions

Region `asia-southeast2`, runtime Node.js 24.

| Function | Jenis | Fungsi |
|----------|-------|--------|
| `dailyReminder` | Terjadwal, 20:00 WIB | Pengingat catat pengeluaran |
| `paydayReminder` | Terjadwal, 07:00 WIB | Pengingat hari gajian |
| `budgetWarning` | Trigger transaksi baru | Peringatan saat sisa anggaran menipis |
| `budgetLimitWarning` | Trigger transaksi baru | Peringatan limit per kategori |
| `generateInsight` | Callable | Insight laporan bulanan (Vertex AI) |
| `getSurvivalTips` | Callable | Tips Survival Mode (Vertex AI) |
| `deleteAccount` | Callable | Hapus akun beserta datanya |

## Menjalankan Proyek

### Prasyarat

- Flutter SDK dengan Dart `>= 3.11.1`
- Node.js 24 (Cloud Functions) dan Firebase CLI + Java (emulator untuk rules test)
- File konfigurasi Firebase berikut **tidak disimpan di repo** (lihat `.gitignore`) dan harus dibuat sendiri:
  - `lib/firebase_options.dart` — lewat `flutterfire configure`
  - `android/app/google-services.json`
  - `ios/Runner/GoogleService-Info.plist`

### Aplikasi

```bash
flutter pub get      # install dependencies
flutter analyze      # static analysis
flutter test         # jalankan semua test (2.051 test)
flutter run          # jalankan di device/emulator
```

### Cloud Functions

```bash
cd functions
npm ci
npm test             # 22 test
```

### Security rules

```bash
cd firestore-tests
npm ci
npm test             # menjalankan emulator Firestore & Storage lalu test
```

## Regenerasi Drift Schema

Setelah mengubah tabel di `lib/core/database/app_database.dart`, naikkan `schemaVersion`, tambahkan langkah migrasi, lalu:

```bash
dart run build_runner build
```

Tidak ada swap pubspec — `drift_dev ^2.x` kompatibel langsung dengan `bloc_test ^10`.

## Catatan & Pekerjaan Terbuka

- **Model AI sudah pensiun** — `generateInsight` dan `getSurvivalTips` masih memanggil `gemini-1.5-flash` lewat `@google-cloud/vertexai`. Model tersebut sudah dipensiunkan Google (24 September 2025) dan SDK-nya sudah deprecated; perlu migrasi ke `@google/genai` dengan model Gemini yang masih aktif.
- **Warning analyzer** — `return` Future tanpa `await` di dalam blok `try`, sehingga `catch` tidak menangkap error async:
  - `lib/core/routing/app_router.dart` (`return redirectForAuthedUser(...)`)
  - `lib/features/challenge/data/ports/challenge_environment_port_impl.dart` (`return either.fold(...)`)
- **App Check** — Callable functions masih `enforceAppCheck: false`.
- **Rilis Android** — Build release masih ditandatangani dengan debug key, dan label launcher masih `penyintas_app`.
- **CI** — Belum ada workflow otomatis; test dijalankan manual.
- **Mata uang** — Registry baru berisi IDR.
