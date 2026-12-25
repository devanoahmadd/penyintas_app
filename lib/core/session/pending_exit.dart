import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';

/// Menuntaskan logout atau hapus akun yang terputus (app mati di tengah
/// jalan). Dijalankan saat app dibuka, sebelum sinkronisasi dimulai.
class PendingExit {
  PendingExit({
    required AccountDeletionMarker deletionMarker,
    required AppDatabase db,
    required String? Function() currentUid,
    required Future<bool> Function() signOut,
    required Future<void> Function() disableLock,
    required Future<void> Function() endLocalSession,
    this.cleanupTimeout = const Duration(seconds: 5),
  }) : _marker = deletionMarker,
       _db = db,
       _currentUid = currentUid,
       _signOut = signOut,
       _disableLock = disableLock,
       _endLocalSession = endLocalSession;

  final AccountDeletionMarker _marker;
  final AppDatabase _db;
  final String? Function() _currentUid;

  /// `true` = berhasil.
  final Future<bool> Function() _signOut;
  final Future<void> Function() _disableLock;
  final Future<void> Function() _endLocalSession;

  /// Hanya untuk plugin (kunci, notifikasi). Sapuan dan `signOut` sengaja
  /// tidak dibatasi: yang selesai terlambat bisa mengenai akun berikutnya.
  final Duration cleanupTimeout;

  /// Tidak pernah melempar: app tetap harus terbuka.
  Future<void> run() async {
    await _aman(_marker.load);
    await _aman(_tuntaskanHapusAkun);
    await _aman(_tuntaskanLogout);
  }

  Future<void> _tuntaskanHapusAkun() async {
    final penanda = _marker.current;
    if (penanda == null) return;
    final uid = penanda.uid;
    // Gagal dibaca = melempar: tanpa tahu pemiliknya, data tidak disapu.
    final pemilik = await _baca(kLocalMetaOwnerUid);
    if (pemilik != null && pemilik != uid) {
      await _marker.clear(); // data ini bukan milik akun yang dihapus
      return;
    }
    final masihLogin = _currentUid() == uid;
    if (penanda.stage == DeletionStage.requested && masihLogin) {
      return; // belum pasti; AccountDeletionResolver menahan app
    }

    if (masihLogin) await _aman(_signOut);
    final tersapu = await _aman(_db.clearAllLocalData);
    await _bersihkan(_disableLock);
    await _bersihkan(_endLocalSession);
    if (tersapu && _currentUid() != uid) await _marker.clear();
  }

  Future<void> _tuntaskanLogout() async {
    final uid = await _baca(kLocalMetaSignOutPendingUid);
    if (uid == null) return;
    final kini = _currentUid();
    final keluar = kini != uid || await _signOut();
    if (kini == null || kini == uid) await _bersihkan(_endLocalSession);
    if (!keluar) return;
    await (_db.delete(
      _db.localMeta,
    )..where((m) => m.key.equals(kLocalMetaSignOutPendingUid))).go();
  }

  Future<String?> _baca(String kunci) async {
    final baris = await (_db.select(
      _db.localMeta,
    )..where((m) => m.key.equals(kunci))).getSingleOrNull();
    return baris?.value;
  }

  Future<void> _bersihkan(Future<void> Function() kerja) =>
      _aman(() => kerja().timeout(cleanupTimeout));

  /// `true` bila [kerja] selesai tanpa galat.
  static Future<bool> _aman(Future<Object?> Function() kerja) async {
    try {
      await kerja();
      return true;
    } catch (e, s) {
      try {
        FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
      } catch (_) {}
      return false;
    }
  }
}
