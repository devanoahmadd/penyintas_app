import 'package:firebase_auth/firebase_auth.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/session/session_token.dart';

/// Dilempar `ensureCurrent` di DALAM transaksi Drift → rollback total.
class SessionChangedException implements Exception {
  const SessionChangedException();
}

/// K4 — penjaga batas akun. `AuthBloc` menyapu data SEBELUM `signOut`, jadi
/// selama jeda itu uid masih akun lama; cek uid saja berlubang. Epoch naik
/// di baris pertama `clearAllLocalData`, menutup lubang itu.
class SessionGuard {
  SessionGuard({required AppDatabase db, required FirebaseAuth auth})
    : _db = db,
      _auth = auth;

  final AppDatabase _db;
  final FirebaseAuth _auth;

  SessionToken? capture() {
    if (_db.sessionSealed) return null;
    final uid = _auth.currentUser?.uid;
    return uid == null ? null : SessionToken(uid, _db.sessionEpoch);
  }

  bool isCurrent(SessionToken t) =>
      _auth.currentUser?.uid == t.uid && _db.sessionEpoch == t.epoch;

  /// WAJIB dipanggil DI DALAM transaksi Drift, tepat sebelum commit. Cek di
  /// luar transaksi = jendela TOCTOU (dikunci T10.18).
  void ensureCurrent(SessionToken t) {
    if (!isCurrent(t)) throw const SessionChangedException();
  }
}
