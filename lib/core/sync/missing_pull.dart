import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';

/// Menambahkan dokumen cloud yang belum ada di HP ini; yang sudah ada tidak
/// disentuh.
class MissingPull<M> {
  MissingPull({
    required SessionGuard session,
    required NetworkInfo networkInfo,
    required PullGuards guards,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _session = session,
       _network = networkInfo,
       _guards = guards,
       _recordError = recordError ?? _keCrashlytics;

  /// Tanpa batas ini satu tarikan yang menggantung menahan semua percobaan
  /// ulang sesudahnya.
  static const _batasServer = Duration(seconds: 30);

  final SessionGuard _session;
  final NetworkInfo _network;
  final PullGuards _guards;
  final void Function(Object, StackTrace) _recordError;

  /// Jenis galat yang sudah dicatat di sesi [_epochCatatan]; percobaan ulang
  /// tidak membanjiri Crashlytics dengan galat yang sama.
  final _sudahDicatat = <String>{};
  int? _epochCatatan;

  /// `Right` = jumlah yang ditambahkan, hanya bila server menjawab.
  ///
  /// [collection] = nama di bawah `users/{uid}/`. [insert] menjalankan
  /// `guard.skip()` dan `ensureCurrent` di dalam transaksi tulisnya.
  Future<Either<Failure, int>> call({
    required String collection,
    required Future<List<M>> Function(String uid) fetch,
    required Future<int> Function(
      List<M> models, {
      required PullGuard guard,
      required void Function() ensureCurrent,
    })
    insert,
  }) async {
    final token = _session.capture();
    if (token == null) return const Left(SessionChangedFailure());
    try {
      if (!await _network.isConnected) return const Left(NetworkFailure());
      final guard = await _guards.begin('users/${token.uid}/$collection');
      final models = await fetch(token.uid).timeout(_batasServer);
      return Right(
        await insert(
          models,
          guard: guard,
          ensureCurrent: () => _session.ensureCurrent(token),
        ),
      );
    } catch (e, s) {
      // Dicek lebih dulu: sapuan logout bisa membuat langkah mana pun gagal.
      if (e is SessionChangedException || !_session.isCurrent(token)) {
        return const Left(SessionChangedFailure());
      }
      _catat(token.epoch, e, s);
      return const Left(ServerFailure());
    }
  }

  void _catat(int epoch, Object e, StackTrace s) {
    if (_epochCatatan != epoch) {
      _epochCatatan = epoch;
      _sudahDicatat.clear();
    }
    final jenis = e is FirebaseException ? e.code : '${e.runtimeType}';
    if (_sudahDicatat.add(jenis)) _recordError(tanpaIsi(e), s);
  }

  static void _keCrashlytics(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }
}
