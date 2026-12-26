import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/session/session_guard.dart';

/// Dilempar body lewat [OutboxTx.abort] → semua tulisan batal.
class OutboxAbort implements Exception {
  const OutboxAbort(this.failure);
  final Failure failure;
}

/// Pegangan yang diterima body [OutboxWriter.write].
class OutboxTx {
  OutboxTx._(this._db, this.uid);

  final AppDatabase _db;
  final String uid;
  bool _adaItem = false;

  /// [path] relatif terhadap `users/{uid}/`, mis. `goals/<id>`.
  Future<void> enqueue({
    required String path,
    required SyncOperation operation,
    Map<String, dynamic> data = const {},
  }) async {
    await _db
        .into(_db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            itemId: path.split('/').last,
            collectionPath: 'users/$uid/$path',
            data: jsonEncode(data),
            operation: operation,
            createdAt: DateTime.now(),
          ),
        );
    _adaItem = true;
  }

  Never abort(Failure failure) => throw OutboxAbort(failure);
}

/// Satu-satunya cara menyimpan data yang harus sampai ke cloud: baris dan item
/// antreannya ditulis dalam SATU transaksi Drift, jadi tidak pernah ada
/// perubahan tersimpan yang tidak akan terkirim.
class OutboxWriter {
  OutboxWriter({
    required AppDatabase db,
    required SessionGuard session,
    required Future<void> Function() requestFlush,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _db = db,
       _session = session,
       _requestFlush = requestFlush,
       _recordError = recordError ?? _keCrashlytics;

  final AppDatabase _db;
  final SessionGuard _session;
  final Future<void> Function() _requestFlush;
  final void Function(Object, StackTrace) _recordError;

  static void _keCrashlytics(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  /// Sesi tidak sah → `NotSignedInFailure`; sesi berganti →
  /// `SessionChangedFailure`; galat lain → [onError], isinya disaring.
  ///
  /// Kiriman diminta sesudah commit dan tidak ditunggu: datanya sudah aman,
  /// jadi gagalnya kiriman bukan gagalnya simpan.
  Future<Either<Failure, T>> write<T>(
    Future<T> Function(OutboxTx tx) body, {
    required Failure onError,
  }) async {
    final token = _session.capture();
    if (token == null) return const Left(NotSignedInFailure());
    final tx = OutboxTx._(_db, token.uid);
    try {
      final hasil = await _db.transaction(() async {
        final nilai = await body(tx);
        _session.ensureCurrent(token); // terakhir, di dalam transaksi
        return nilai;
      });
      if (tx._adaItem) _flushNanti();
      return Right(hasil);
    } catch (e, s) {
      // Dicek lebih dulu: sapuan logout bisa membuat body gagal dengan sebab
      // apa pun, dan pengguna yang sedang keluar tidak perlu pesan galat.
      if (e is SessionChangedException || !_session.isCurrent(token)) {
        return const Left(SessionChangedFailure());
      }
      if (e is OutboxAbort) return Left(e.failure);
      _recordError(tanpaIsi(e), s);
      return Left(onError);
    }
  }

  /// `Future.sync` mengubah lemparan SINKRON jadi Future gagal yang ikut
  /// ditelan.
  void _flushNanti() => unawaited(
    Future.sync(
      _requestFlush,
    ).catchError((Object e, StackTrace s) => _recordError(tanpaIsi(e), s)),
  );
}
