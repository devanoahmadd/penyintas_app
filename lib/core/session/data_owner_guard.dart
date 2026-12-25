import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';

/// V1 (§6.4g) — ikat isi database ke IDENTITAS, bukan ke peristiwa logout.
/// Peristiwa bisa terlewat (sign-out paksa tak lewat `SignOutRequested`);
/// identitas selalu bisa diperiksa. Dipanggil di baris pertama bootstrap.
class DataOwnerGuard {
  DataOwnerGuard({
    required AppDatabase db,
    required FirebaseAuth auth,
    required Future<void> Function() onForeignDataCleared,
  }) : _db = db,
       _auth = auth,
       _onForeignDataCleared = onForeignDataCleared;

  final AppDatabase _db;
  final FirebaseAuth _auth;
  final Future<void> Function() _onForeignDataCleared;

  Future<void> bindCurrentUser() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return; // segel tetap seperti adanya
    final row = await (_db.select(
      _db.localMeta,
    )..where((m) => m.key.equals(kLocalMetaOwnerUid))).getSingleOrNull();
    final pemilik = row?.value;
    if (pemilik == uid) {
      _db.openSessionSeal();
      return; // sama → antrean tertunda akun ini selamat
    }
    if (pemilik != null) {
      // Isi milik akun LAIN. Sapu dulu: epoch naik di baris pertama
      // clearAllLocalData → unit kerja akun lama yang masih berjalan ditolak
      // (K4). Sapuan gagal merambat dan segel tetap tertutup: akun ini berdiri
      // di atas data akun lain, dan router mengarahkannya ke /login.
      await _db.clearAllLocalData();
      try {
        await _onForeignDataCleared(); // pengingat OS, cache — di luar Drift
      } catch (e, s) {
        try {
          FirebaseCrashlytics.instance.recordError(e, s);
        } catch (_) {}
      }
    }
    // Kosong (adopsi) atau baru disapu → akun ini pemiliknya.
    // Penanda keluar milik sesi sebelumnya dihapus bersamanya; kalau tersisa,
    // akun ini dikeluarkan saat app dibuka berikutnya.
    await _db.transaction(() async {
      await (_db.delete(
        _db.localMeta,
      )..where((m) => m.key.equals(kLocalMetaSignOutPendingUid))).go();
      await _db
          .into(_db.localMeta)
          .insertOnConflictUpdate(
            LocalMetaCompanion.insert(key: kLocalMetaOwnerUid, value: uid),
          );
    });
    // SESUDAH pemilik tertulis: penulisan gagal = segel tetap tertutup.
    _db.openSessionSeal();
  }
}
