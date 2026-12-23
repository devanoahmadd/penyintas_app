import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/constants/split_link.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_remote_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/transaction_repository.dart';

class TransactionRepositoryImpl implements TransactionRepository {
  TransactionRepositoryImpl({
    required TransactionLocalDataSource localDataSource,
    required TransactionRemoteDataSource remoteDataSource,
    required NetworkInfo networkInfo,
    required FirebaseAuth auth,
    required Future<void> Function() requestFlush,
    required SessionGuard session,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _local = localDataSource,
       _remote = remoteDataSource,
       _networkInfo = networkInfo,
       _auth = auth,
       _requestFlush = requestFlush,
       _session = session,
       _recordError = recordError ?? _keCrashlytics;

  final TransactionLocalDataSource _local;
  final TransactionRemoteDataSource _remote;
  final NetworkInfo _networkInfo;
  final FirebaseAuth _auth;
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
    }
  }

  @override
  Future<Either<Failure, void>> addTransaction(
    TransactionEntity transaction,
  ) async {
    try {
      final model = TransactionModel.fromEntity(transaction);
      await _local.saveTransaction(model);

      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Right(null);

      final syncData = model.toFirestore();
      final path = 'users/$uid/transactions/${model.id}';

      if (await _networkInfo.isConnected) {
        try {
          await _remote.saveTransaction(model);
          await _local.markSynced(model.id);
        } catch (e, stack) {
          _logError(e, stack);
          await _local.addToSyncQueue(
            itemId: model.id,
            collectionPath: path,
            data: syncData,
            operation: SyncOperation.create,
          );
        }
      } else {
        await _local.addToSyncQueue(
          itemId: model.id,
          collectionPath: path,
          data: syncData,
          operation: SyncOperation.create,
        );
      }

      return const Right(null);
    } catch (e, stack) {
      _logError(e, stack);
      return const Left(CacheFailure());
    }
  }

  @override
  Future<Either<Failure, void>> updateTransaction(
    TransactionEntity transaction,
  ) async {
    try {
      final model = TransactionModel.fromEntity(transaction);
      // K1 — push langsung di sini bisa mendarat SETELAH update ledger dan
      // menimpa nominal baru dengan yang basi. Penentu = awalan txId.
      // `await` wajib: `return` Future tanpa await melewati `catch` di bawah,
      // sehingga galat Drift lolos sebagai Future gagal, bukan `Left`.
      if (isSplitTxId(model.id)) {
        return await _tulisSplit(
          (uid, ensure) => _local.updateSplitTxWithQueue(
            model,
            uid: uid,
            ensureSession: ensure,
          ),
        );
      }
      await _local.updateTransaction(model);

      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Right(null);

      final path = 'users/$uid/transactions/${model.id}';

      if (await _networkInfo.isConnected) {
        try {
          await _remote.updateTransaction(model);
          await _local.markSynced(model.id);
        } catch (e, stack) {
          _logError(e, stack);
          await _local.addToSyncQueue(
            itemId: model.id,
            collectionPath: path,
            data: model.toFirestore(),
            operation: SyncOperation.update,
          );
        }
      } else {
        await _local.addToSyncQueue(
          itemId: model.id,
          collectionPath: path,
          data: model.toFirestore(),
          operation: SyncOperation.update,
        );
      }

      return const Right(null);
    } catch (e, stack) {
      _logError(e, stack);
      return const Left(CacheFailure());
    }
  }

  @override
  Future<Either<Failure, void>> deleteTransaction(String id) async {
    try {
      // K1 — hapus langsung atas dokumen yang create-nya masih mengantre
      // "berhasil" (dokumen belum ada), lalu flush menghidupkan zombie yang
      // dibaca CF budget. Lewat antrean, urutan create → delete terjaga.
      if (isSplitTxId(id)) {
        return await _tulisSplit((uid, ensure) async {
          await _local.deleteSplitTxWithQueue(
            id,
            uid: uid,
            ensureSession: ensure,
          );
          return true;
        });
      }
      await _local.deleteTransaction(id);

      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Right(null);

      final path = 'users/$uid/transactions/$id';

      if (await _networkInfo.isConnected) {
        try {
          await _remote.deleteTransaction(id);
        } catch (e, stack) {
          _logError(e, stack);
          await _local.addToSyncQueue(
            itemId: id,
            collectionPath: path,
            data: {},
            operation: SyncOperation.delete,
          );
        }
      } else {
        await _local.addToSyncQueue(
          itemId: id,
          collectionPath: path,
          data: {},
          operation: SyncOperation.delete,
        );
      }

      return const Right(null);
    } catch (e, stack) {
      _logError(e, stack);
      return const Left(CacheFailure());
    }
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
  Future<Either<Failure, void>> deleteTransactionsBySourceBill(
    int billId,
  ) async {
    try {
      // Ambil txId target DULU (sebelum delete) untuk enqueue remote delete.
      final targets = await _local.getBySourceBillId(billId);
      await _local.deleteBySourceBillId(billId);

      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Right(null);

      for (final model in targets) {
        final path = 'users/$uid/transactions/${model.id}';
        if (await _networkInfo.isConnected) {
          try {
            await _remote.deleteTransaction(model.id);
          } catch (e, stack) {
            _logError(e, stack);
            await _local.addToSyncQueue(
              itemId: model.id,
              collectionPath: path,
              data: {},
              operation: SyncOperation.delete,
            );
          }
        } else {
          await _local.addToSyncQueue(
            itemId: model.id,
            collectionPath: path,
            data: {},
            operation: SyncOperation.delete,
          );
        }
      }
      return const Right(null);
    } catch (e, stack) {
      _logError(e, stack);
      return const Left(CacheFailure());
    }
  }
}
