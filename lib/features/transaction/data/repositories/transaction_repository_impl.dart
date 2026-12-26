import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/constants/split_link.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/transaction_repository.dart';

class TransactionRepositoryImpl implements TransactionRepository {
  TransactionRepositoryImpl({
    required TransactionLocalDataSource localDataSource,
    required OutboxWriter outbox,
    required Future<void> Function() requestFlush,
    required SessionGuard session,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _local = localDataSource,
       _outbox = outbox,
       _requestFlush = requestFlush,
       _session = session,
       _recordError = recordError ?? _keCrashlytics;

  final TransactionLocalDataSource _local;
  final OutboxWriter _outbox;

  /// Dua ini hanya untuk jalur `split_*`, yang menulis lewat datasource-nya.
  final Future<void> Function() _requestFlush;
  final SessionGuard _session;

  /// Seam test (pola `SplitRepositoryImpl.recordError`); produksi = Crashlytics.
  final void Function(Object, StackTrace) _recordError;

  static void _keCrashlytics(Object e, StackTrace stack) {
    try {
      FirebaseCrashlytics.instance.recordError(e, stack);
    } catch (_) {}
  }

  /// §7.2 — `note` transaksi (untuk `split_*` = judul split) ikut termuat di
  /// `SqliteException.toString()`, jadi isi galat disaring dulu.
  void _logError(Object e, StackTrace stack) =>
      _recordError(tanpaIsi(e), stack);

  /// Pemanggil tulis TIDAK menunggu flush. `Future.sync` mengubah lemparan
  /// SINKRON jadi Future gagal yang ikut ditelan; tanpa itu lemparan merambat
  /// sebagai galat padahal data sudah ter-commit.
  void _flushNanti() {
    unawaited(
      Future.sync(
        _requestFlush,
      ).catchError((Object e, StackTrace s) => _logError(e, s)),
    );
  }

  /// K1 + V4 — SATU pemilik jalur `split_*`: selalu antrean, tak pernah push
  /// langsung (berbagi urutan per path dengan ledger split, K2a). Tanpa login
  /// → gagal-tertutup (C9), bukan tulis lokal tanpa antrean.
  Future<Either<Failure, void>> _tulisSplit(
    Future<bool> Function(String uid, void Function() ensureSession) tulis,
  ) async {
    final token = _session.capture();
    if (token == null) return const Left(NotSignedInFailure());
    try {
      final ada = await tulis(token.uid, () => _session.ensureCurrent(token));
      if (!ada) return const Left(CacheFailure());
      _flushNanti();
      return const Right(null);
    } on SessionChangedException {
      return const Left(SessionChangedFailure());
    } catch (e, stack) {
      _logError(e, stack);
      return const Left(CacheFailure());
    }
  }

  /// Isi antrean = baris yang benar-benar tersimpan, bukan isian layar.
  Future<void> _antreBaris(
    OutboxTx tx,
    String id,
    SyncOperation operation,
  ) async => tx.enqueue(
    path: 'transactions/$id',
    operation: operation,
    data: (await _local.findById(id))!.toFirestore(),
  );

  @override
  Future<Either<Failure, void>> addTransaction(TransactionEntity transaction) =>
      _outbox.write((tx) async {
        await _local.saveTransaction(
          TransactionModel.fromEntity(transaction).copyWith(isSynced: false),
        );
        await _antreBaris(tx, transaction.id, SyncOperation.create);
      }, onError: const CacheFailure());

  @override
  Future<Either<Failure, void>> updateTransaction(
    TransactionEntity transaction, {
    bool goalChanged = false,
  }) async {
    final model = TransactionModel.fromEntity(transaction);
    // K1 — penentu jalur split = awalan txId.
    if (isSplitTxId(model.id)) {
      return _tulisSplit(
        (uid, ensure) => _local.updateSplitTxWithQueue(
          model,
          goalChanged: goalChanged,
          uid: uid,
          ensureSession: ensure,
        ),
      );
    }
    return _outbox.write((tx) async {
      // Nol baris = sudah dihapus; layar yang basi tidak menghidupkannya lagi.
      if (await _local.updateTransaction(model, goalChanged: goalChanged) ==
          0) {
        tx.abort(const CacheFailure());
      }
      await _antreBaris(tx, model.id, SyncOperation.update);
    }, onError: const CacheFailure());
  }

  @override
  Future<Either<Failure, void>> deleteTransaction(String id) async {
    if (isSplitTxId(id)) {
      return _tulisSplit((uid, ensure) async {
        await _local.deleteSplitTxWithQueue(
          id,
          uid: uid,
          ensureSession: ensure,
        );
        return true;
      });
    }
    // Selalu lewat antrean: hapus langsung saat create-nya masih antre akan
    // "berhasil", lalu create itu menghidupkannya lagi di cloud.
    return _outbox.write((tx) async {
      await _local.deleteTransaction(id);
      await tx.enqueue(
        path: 'transactions/$id',
        operation: SyncOperation.delete,
      );
    }, onError: const CacheFailure());
  }

  @override
  Future<Either<Failure, List<TransactionEntity>>> getTransactions({
    required DateTime from,
    required DateTime to,
    String? categoryFilter,
  }) async {
    try {
      var models = await _local.getTransactionsByDateRange(from, to);
      if (categoryFilter != null) {
        models = models.where((m) => m.category == categoryFilter).toList();
      }
      return Right(models.map((m) => m.toEntity()).toList());
    } catch (e, stack) {
      _logError(e, stack);
      return const Left(CacheFailure());
    }
  }

  @override
  Stream<Either<Failure, List<TransactionEntity>>> watchTodayTransactions() {
    return _local.watchTodayTransactions().map(
      (models) => Right<Failure, List<TransactionEntity>>(
        models.map((m) => m.toEntity()).toList(),
      ),
    );
  }

  @override
  Stream<void> watchTransactionChanges() => _local.watchTransactionChanges();

  /// Implementasi lengkap: hapus lokal + antre hapus remote.
  ///
  /// NOL PEMANGGIL secara sengaja (D7) — bukan pekerjaan yang tertinggal.
  /// Lihat [DeleteTransactionsBySourceBillUseCase] untuk alasannya.
  @override
  Future<Either<Failure, void>> deleteTransactionsBySourceBill(int billId) =>
      _outbox.write((tx) async {
        final targets = await _local.getBySourceBillId(billId);
        await _local.deleteBySourceBillId(billId);
        for (final model in targets) {
          await tx.enqueue(
            path: 'transactions/${model.id}',
            operation: SyncOperation.delete,
          );
        }
      }, onError: const CacheFailure());
}
