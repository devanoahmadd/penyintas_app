import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_local_datasource.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_remote_datasource.dart';
import 'package:penyintas_app/features/notification/domain/repositories/notification_repository.dart';

class NotificationRepositoryImpl implements NotificationRepository {
  NotificationRepositoryImpl({
    required NotificationLocalDatasource local,
    required NotificationRemoteDatasource remote,
  }) : _local = local,
       _remote = remote;

  final NotificationLocalDatasource _local;
  final NotificationRemoteDatasource _remote;

  /// Catat error ke Crashlytics, aman saat Firebase belum siap (mis. di test).
  static void _logError(Object e, StackTrace stack) {
    try {
      FirebaseCrashlytics.instance.recordError(e, stack);
    } catch (_) {}
  }

  @override
  Future<Either<Failure, bool>> requestPermission() async {
    try {
      final granted = await _local.requestPermission();
      return Right(granted);
    } catch (e, s) {
      _logError(e, s);
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> scheduleDailyReminder({
    required int hour,
    required int minute,
  }) async {
    try {
      await _local.scheduleDailyReminder(hour: hour, minute: minute);
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> cancelDailyReminder() async {
    try {
      await _local.cancelDailyReminder();
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> cancelAllScheduled() async {
    try {
      await _local.cancelAllScheduled();
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(CacheFailure(e.toString()));
    }
  }

  /// Pelepasan token perangkat yang sedang berjalan; tidak pernah melempar.
  Future<void>? _pelepasan;

  @override
  Future<Either<Failure, void>> registerToken(String uid) async {
    try {
      // Login cepat sesudah logout: tanpa menunggu, token yang baru didaftarkan
      // ikut terhapus oleh pelepasan milik akun sebelumnya.
      await _pelepasan;
      final token = await _remote.getFcmToken();
      if (token == null) return const Right(null);
      await _remote.registerToken(uid, token);
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(ServerFailure(e.toString()));
    }
  }

  /// Token perangkat dihapus lebih dulu: itu saja sudah menghentikan
  /// notifikasi akun lama. Dokumennya bergantung pada Firestore dan boleh
  /// tertinggal.
  @override
  Future<Either<Failure, void>> unregisterToken(String uid) async {
    Failure? galat;
    void catat(Object e, StackTrace s) {
      _logError(e, s);
      galat ??= ServerFailure(e.toString());
    }

    String? token;
    Future<void> lepasDariPerangkat() async {
      try {
        token = await _remote.getFcmToken();
      } catch (e, s) {
        catat(e, s);
      }
      try {
        await _remote.deleteToken();
      } catch (e, s) {
        catat(e, s);
      }
    }

    // Dicatat SEBELUM await pertama, supaya pengambilan nilai token ikut
    // ditunggu [registerToken].
    await (_pelepasan = lepasDariPerangkat());

    final nilai = token;
    if (nilai != null) {
      try {
        await _remote.unregisterToken(uid, nilai);
      } catch (e, s) {
        catat(e, s);
      }
    }
    final g = galat;
    return g == null ? const Right(null) : Left(g);
  }

  @override
  Future<Either<Failure, bool>> getPushEnabled(String uid) async {
    try {
      return Right(await _remote.getPushEnabled(uid));
    } catch (e, s) {
      _logError(e, s);
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> setPushEnabled(String uid, bool enabled) async {
    try {
      await _remote.setPushEnabled(uid, enabled);
      return const Right(null);
    } catch (e, s) {
      _logError(e, s);
      return Left(ServerFailure(e.toString()));
    }
  }
}
