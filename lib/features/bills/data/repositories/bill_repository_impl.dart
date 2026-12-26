import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_local_datasource.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_remote_datasource.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';

/// Simpan lokal = operasi sukses. Tiap perubahan ditulis bersama item antreannya
/// lewat [OutboxWriter]; `SyncService` yang mengirim.
class BillRepositoryImpl implements BillRepository {
  BillRepositoryImpl({
    required BillLocalDatasource local,
    required BillRemoteDatasource remote,
    required NetworkInfo networkInfo,
    required OutboxWriter outbox,
    required SessionGuard session,
  }) : _local = local,
       _remote = remote,
       _network = networkInfo,
       _outbox = outbox,
       _session = session;

  final BillLocalDatasource _local;
  final BillRemoteDatasource _remote;
  final NetworkInfo _network;
  final OutboxWriter _outbox;
  final SessionGuard _session;

  // Wrapper aman-test (pola GoalRepositoryImpl._logError):
  // Crashlytics tanpa Firebase.initializeApp (unit test) tidak boleh crash.
  static void _logError(Object e, StackTrace s, String reason) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s, reason: reason);
    } catch (_) {}
  }

  @override
  Stream<Either<Failure, List<BillEntity>>> watchActiveBills() => _local
      .watchActive()
      .map((list) => Right<Failure, List<BillEntity>>(list));

  @override
  Future<Either<Failure, int>> createBill(BillModel model) =>
      _outbox.write((tx) async {
        final id = await _local.createBill(model);
        await _antre(tx, id, SyncOperation.create);
        return id;
      }, onError: const CacheFailure('Gagal menyimpan tagihan.'));

  @override
  Future<Either<Failure, void>> updateBill({
    required int id,
    required BillProgress seen,
    required BillModel model,
  }) => _outbox.write((tx) async {
    final kini = await _local.findEntityById(id);
    if (kini == null || BillProgress.of(kini) != seen) {
      tx.abort(const BillChangedFailure());
    }
    await _local.updateBill(id, model);
    await _antre(tx, id, SyncOperation.update);
  }, onError: const CacheFailure('Gagal memperbarui tagihan.'));

  /// Antrekan baris tagihan [id] apa adanya, sesudah ditulis.
  Future<void> _antre(OutboxTx tx, int id, SyncOperation operation) async {
    final cloudId = await _local.ensureCloudId(id);
    await tx.enqueue(
      path: 'bills/$cloudId',
      operation: operation,
      data: (await _local.findById(id))!.toFirestore(),
    );
  }

  @override
  Future<Either<Failure, void>> deleteBill(int id) => _outbox.write((tx) async {
    // Dibaca SEBELUM barisnya dihapus.
    final cloudId = (await _local.findById(id))?.cloudId;
    await _local.deleteBill(id);
    // Tanpa id cloud = belum pernah terkirim.
    if (cloudId == null || cloudId.isEmpty) return;
    await tx.enqueue(path: 'bills/$cloudId', operation: SyncOperation.delete);
  }, onError: const CacheFailure('Gagal menghapus tagihan.'));

  @override
  Future<Either<Failure, BillEntity?>> getBillById(int id) async {
    try {
      final bill = await _local.findEntityById(id);
      return Right(bill);
    } catch (e, s) {
      _logError(e, s, 'getBillById');
      return Left(CacheFailure('Gagal memuat tagihan.'));
    }
  }

  @override
  Future<Either<Failure, void>> applyBillPayment({
    required int id,
    required DateTime newDueDate,
    required int newInstallmentsPaid,
    required BillStatus newStatus,
  }) async {
    try {
      await _local.applyPayment(
        id: id,
        newDueDate: newDueDate,
        newInstallmentsPaid: newInstallmentsPaid,
        newStatus: newStatus,
      );
      return const Right(null);
    } catch (e, s) {
      _logError(e, s, 'applyBillPayment');
      return Left(CacheFailure('Gagal memperbarui tagihan.'));
    }
  }

  @override
  Future<Either<Failure, void>> restoreBillPayment({
    required int id,
    required DateTime dueDate,
    required int installmentsPaid,
    required BillStatus status,
  }) async {
    try {
      await _local.restorePayment(
        id: id,
        dueDate: dueDate,
        installmentsPaid: installmentsPaid,
        status: status,
      );
      return const Right(null);
    } catch (e, s) {
      _logError(e, s, 'restoreBillPayment');
      return Left(CacheFailure('Gagal membatalkan pembayaran tagihan.'));
    }
  }

  @override
  Future<Either<Failure, int>> syncBillsFromRemote() async {
    try {
      // Ditangkap SEBELUM tarikan: jawaban yang tiba sesudah logout ditolak di
      // dalam transaksinya, bukan ditulis ke database yang baru disapu.
      final token = _session.capture();
      if (token == null) return const Left(SessionChangedFailure());
      if (await _local.hasAnyBills()) return const Right(0);
      if (!await _network.isConnected) return const Right(0);

      final antre = await _local.pendingIds(token.uid);
      final models = await _remote.getBills();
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
      _logError(e, s, 'syncBillsFromRemote');
      return Left(CacheFailure('Gagal memulihkan tagihan.'));
    }
  }
}
