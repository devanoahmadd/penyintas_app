import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_local_datasource.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_remote_datasource.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/bills/domain/usecases/mark_bill_paid_usecase.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

/// Simpan lokal = operasi sukses. Tiap perubahan ditulis bersama item antreannya
/// lewat [OutboxWriter]; `SyncService` yang mengirim.
class BillRepositoryImpl implements BillRepository {
  BillRepositoryImpl({
    required BillLocalDatasource local,
    required TransactionLocalDataSource transactions,
    required BillRemoteDatasource remote,
    required NetworkInfo networkInfo,
    required OutboxWriter outbox,
    required SessionGuard session,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _local = local,
       _transactions = transactions,
       _remote = remote,
       _network = networkInfo,
       _outbox = outbox,
       _session = session,
       _recordError = recordError;

  final BillLocalDatasource _local;
  final TransactionLocalDataSource _transactions;
  final BillRemoteDatasource _remote;
  final NetworkInfo _network;
  final OutboxWriter _outbox;
  final SessionGuard _session;
  final void Function(Object, StackTrace)? _recordError;

  // Wrapper aman-test (pola GoalRepositoryImpl._logError):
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
    await _masihSama(tx, id, seen);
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

  /// Tagihan [id] selama masih seperti [seen]; selain itu operasinya batal.
  Future<BillEntity> _masihSama(OutboxTx tx, int id, BillProgress seen) async {
    final kini = await _local.findEntityById(id);
    if (kini == null || BillProgress.of(kini) != seen) {
      tx.abort(const BillChangedFailure());
    }
    return kini;
  }

  @override
  Future<Either<Failure, BillProgress>> payBill({
    required int billId,
    required BillProgress seen,
    TransactionEntity? transaction,
  }) => _outbox.write((tx) async {
    final maju = markBillPaid(bill: await _masihSama(tx, billId, seen));
    if (transaction != null) {
      final model = TransactionModel.fromEntity(
        transaction,
      ).copyWith(isSynced: false);
      await _transactions.saveTransaction(model);
      await tx.enqueue(
        path: 'transactions/${model.id}',
        operation: SyncOperation.create,
        data: (await _transactions.findById(model.id))!.toFirestore(),
      );
    }
    await _local.setProgress(
      billId,
      BillProgress(
        dueDate: maju.newDueDate,
        installmentsPaid: maju.newInstallmentsPaid,
        status: maju.newStatus,
      ),
    );
    await _antre(tx, billId, SyncOperation.update);
    return BillProgress.of((await _local.findEntityById(billId))!);
  }, onError: const CacheFailure('Gagal memperbarui tagihan.'));

  @override
  Future<Either<Failure, void>> undoBillPayment({
    required int billId,
    required BillProgress expected,
    required BillProgress restoreTo,
    String? txId,
  }) => _outbox.write((tx) async {
    await _masihSama(tx, billId, expected);
    await _local.setProgress(billId, restoreTo);
    if (txId != null) {
      // Sudah dihapus pengguna = nol baris, bukan kegagalan.
      await _transactions.deleteTransaction(txId);
      await tx.enqueue(
        path: 'transactions/$txId',
        operation: SyncOperation.delete,
      );
    }
    await _antre(tx, billId, SyncOperation.update);
  }, onError: const CacheFailure('Gagal membatalkan pembayaran tagihan.'));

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
