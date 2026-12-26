import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/pending_docs.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';

/// Membuat [PullGuard] untuk satu tarikan.
class PullGuards {
  PullGuards({required AppDatabase db, required SentPaths sent})
    : _db = db,
      _sent = sent;

  final AppDatabase _db;
  final SentPaths _sent;

  /// Dipanggil SEBELUM bertanya ke server. [collectionPath] =
  /// `users/{uid}/categories`.
  Future<PullGuard> begin(String collectionPath) async {
    // Nomornya diambil SEBELUM antrean dibaca: item yang terkirim di antara
    // keduanya hilang dari antrean, tetapi tercatat sesudah nomor ini.
    final mark = _sent.mark;
    return PullGuard._(
      _db,
      _sent,
      collectionPath,
      mark,
      await pendingDocIds(_db, collectionPath),
    );
  }
}

class PullGuard {
  PullGuard._(
    this._db,
    this._sent,
    this._collectionPath,
    this._mark,
    this._antreAwal,
  );

  final AppDatabase _db;
  final SentPaths _sent;
  final String _collectionPath;
  final int _mark;
  final Set<String> _antreAwal;

  /// Id dokumen yang jawabannya mungkin basi: antre saat tarikan dimulai, antre
  /// sekarang, atau terkirim di antaranya. Dipanggil di DALAM transaksi
  /// penulisan hasil tarikan.
  Future<Set<String>> skip() async {
    final awalan = '$_collectionPath/';
    return {
      ..._antreAwal,
      ...await pendingDocIds(_db, _collectionPath),
      for (final p in _sent.since(_mark))
        if (p.startsWith(awalan)) p.substring(awalan.length),
    };
  }
}
