import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/features/goal/data/datasources/goal_local_datasource.dart';
import 'package:penyintas_app/features/goal/data/datasources/goal_remote_datasource.dart';
import 'package:penyintas_app/features/goal/domain/entities/goal_entity.dart';
import 'package:penyintas_app/features/goal/domain/repositories/goal_repository.dart';

/// Simpan lokal = operasi sukses. Tiap perubahan ditulis bersama item antreannya
/// lewat [OutboxWriter]; `SyncService` yang mengirim.
class GoalRepositoryImpl implements GoalRepository {
  GoalRepositoryImpl({
    required GoalLocalDatasource local,
    required GoalRemoteDatasource remote,
    required NetworkInfo networkInfo,
    required OutboxWriter outbox,
    required SessionGuard session,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _local = local,
       _remote = remote,
       _network = networkInfo,
       _outbox = outbox,
       _session = session,
       _recordError = recordError;

  final GoalLocalDatasource _local;
  final GoalRemoteDatasource _remote;
  final NetworkInfo _network;
  final OutboxWriter _outbox;
  final SessionGuard _session;
  final void Function(Object, StackTrace)? _recordError;

  // Wrapper aman-test (pola TransactionRepositoryImpl._logError):
  // Crashlytics tanpa Firebase.initializeApp (unit test) tidak boleh crash.
  void _logError(Object e, StackTrace s, String reason) {
    // Galat Drift memuat isi barisnya.
    final galat = tanpaIsi(e);
    final catat = _recordError;
    if (catat != null) return catat(galat, s);
    try {
      FirebaseCrashlytics.instance.recordError(galat, s, reason: reason);
    } catch (_) {}
  }

  @override
  Future<Either<Failure, List<GoalEntity>>> loadGoals() async {
    try {
      final goals = await _local.loadGoals();
      return Right(goals);
    } catch (e, s) {
      _logError(e, s, 'loadGoals');
      return Left(CacheFailure('Gagal memuat daftar tujuan tabungan.'));
    }
  }

  @override
  Future<Either<Failure, void>> createGoal({
    required String title,
    required int targetAmount,
    required DateTime targetDate,
  }) => _outbox.write((tx) async {
    final model = await _local.createGoal(
      title: title,
      targetAmount: targetAmount,
      targetDate: targetDate,
    );
    await tx.enqueue(
      path: 'goals/${model.firestoreId}',
      operation: SyncOperation.create,
      data: model.toFirestore(),
    );
  }, onError: const CacheFailure('Gagal menyimpan tujuan tabungan.'));

  @override
  Future<Either<Failure, void>> linkTransaction({
    required String txId,
    required int goalId,
  }) => _ubahTautan(
    txId,
    () => _local.linkTransaction(txId: txId, goalId: goalId),
    const CacheFailure('Gagal mengaitkan transaksi ke tujuan.'),
  );

  @override
  Future<Either<Failure, void>> unlinkTransaction(String txId) => _ubahTautan(
    txId,
    () => _local.unlinkTransaction(txId),
    const CacheFailure('Gagal melepas kaitan transaksi.'),
  );

  /// Tautan tersimpan di dokumen transaksi, bukan di goal.
  Future<Either<Failure, void>> _ubahTautan(
    String txId,
    Future<int> Function() ubah,
    Failure gagal,
  ) => _outbox.write((tx) async {
    if (await ubah() == 0) tx.abort(gagal);
    await tx.enqueue(
      path: 'transactions/$txId',
      operation: SyncOperation.update,
      data: await _local.transactionData(txId),
    );
  }, onError: gagal);

  @override
  Future<Either<Failure, void>> completeGoal(int goalId) =>
      _outbox.write((tx) async {
        await _local.completeGoal(goalId);
        if (await _local.findById(goalId) == null) return;
        final firestoreId = await _local.ensureFirestoreId(goalId);
        await tx.enqueue(
          path: 'goals/$firestoreId',
          operation: SyncOperation.update,
          data: (await _local.findById(goalId))!.toFirestore(),
        );
      }, onError: const CacheFailure('Gagal menandai tujuan selesai.'));

  /// Transaksi yang tertaut hanya dilepas di HP ini. Dokumen cloud-nya masih
  /// menyebut `goalCloudId` goal ini sampai transaksinya diubah; id itu tidak
  /// menunjuk ke mana pun.
  @override
  Future<Either<Failure, void>> deleteGoal(int goalId) =>
      _outbox.write((tx) async {
        // Dibaca SEBELUM barisnya dihapus.
        final firestoreId = await _local.firestoreIdOf(goalId);
        await _local.deleteGoal(goalId);
        // Tanpa id cloud = belum pernah terkirim.
        if (firestoreId == null || firestoreId.isEmpty) return;
        await tx.enqueue(
          path: 'goals/$firestoreId',
          operation: SyncOperation.delete,
        );
      }, onError: const CacheFailure('Gagal menghapus tujuan tabungan.'));

  @override
  Future<Either<Failure, int>> syncGoalsFromRemote() async {
    try {
      // Ditangkap SEBELUM tarikan: jawaban yang tiba sesudah logout ditolak di
      // dalam transaksinya, bukan ditulis ke database yang baru disapu.
      final token = _session.capture();
      if (token == null) return const Left(SessionChangedFailure());
      if (await _local.hasAnyGoals()) return const Right(0);
      if (!await _network.isConnected) return const Right(0);

      final antre = await _local.pendingIds(token.uid);
      final models = await _remote.getGoals();
      if (models.isEmpty) return const Right(0);

      await _local.upsertFromRemote(
        models,
        uid: token.uid,
        pendingBefore: antre,
        ensureCurrent: () => _session.ensureCurrent(token),
      );
      return Right(models.length);
    } on SessionChangedException {
      return const Left(SessionChangedFailure());
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e, s) {
      _logError(e, s, 'syncGoalsFromRemote');
      return Left(CacheFailure('Gagal memulihkan tujuan tabungan.'));
    }
  }
}
