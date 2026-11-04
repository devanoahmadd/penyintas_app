import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:penyintas_app/core/constants/split_link.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';

abstract class TransactionLocalDataSource {
  Future<void> saveTransaction(TransactionModel model);
  Future<void> updateTransaction(TransactionModel model);
  Future<void> deleteTransaction(String txId);
  Future<List<TransactionModel>> getTodayTransactions();
  Future<List<TransactionModel>> getTransactionsByDateRange(
    DateTime from,
    DateTime to,
  );
  Stream<List<TransactionModel>> watchTodayTransactions();

  /// Sinyal perubahan tabel transaksi (insert/update/delete) — tanpa
  /// memmaterialisasi baris. Dipakai konsumen yang perlu recompute saat
  /// transaksi berubah (mis. BudgetLimitsBloc) lintas rentang waktu apa pun.
  Stream<void> watchTransactionChanges();
  Future<void> markSynced(String txId);
  Future<List<TransactionModel>> getUnsyncedTransactions();
  Future<void> addToSyncQueue({
    required String itemId,
    required String collectionPath,
    required Map<String, dynamic> data,
    required SyncOperation operation,
  });

  /// Ambil semua transaksi yang bersumber dari bill [billId] (untuk enqueue
  /// remote-delete sebelum hapus lokal).
  Future<List<TransactionModel>> getBySourceBillId(int billId);

  /// Hapus semua transaksi yang bersumber dari bill [billId] (undo tagihan, K2).
  Future<void> deleteBySourceBillId(int billId);

  /// K1 + V4 (A3) — edit transaksi `split_*`: tulis + item antrean `update`
  /// (merge, §6.4b) dalam SATU transaksi Drift. Baris hilang → `false`, NOL
  /// tulisan — salinan sheet yang basi tak pernah menghidupkan baris yang
  /// sudah dihapus atau disapu (BUKAN upsert). Split tertaut terbuka → hanya
  /// kategori & catatan (E9 ditegakkan di sini, bukan hanya di widget).
  /// [ensureSession] dipanggil TERAKHIR di dalam transaksi (K4).
  Future<bool> updateSplitTxWithQueue(
    TransactionModel edit, {
    required String uid,
    required void Function() ensureSession,
  });

  /// K1 (A3) — hapus baris + item antrean `delete` dalam satu transaksi Drift.
  Future<void> deleteSplitTxWithQueue(
    String txId, {
    required String uid,
    required void Function() ensureSession,
  });
}

class TransactionLocalDataSourceImpl implements TransactionLocalDataSource {
  TransactionLocalDataSourceImpl(this._db);
  final AppDatabase _db;

  @override
  Future<void> saveTransaction(TransactionModel model) => _db
      .into(_db.transactions)
      .insertOnConflictUpdate(model.toDriftCompanion());

  @override
  Future<void> updateTransaction(TransactionModel model) => _db
      .into(_db.transactions)
      .insertOnConflictUpdate(model.toDriftCompanion());

  @override
  Future<void> deleteTransaction(String txId) =>
      (_db.delete(_db.transactions)..where((t) => t.txId.equals(txId))).go();

  @override
  Future<List<TransactionModel>> getTodayTransactions() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
    final rows =
        await (_db.select(_db.transactions)
              ..where(
                (t) =>
                    t.date.isBiggerOrEqualValue(start) &
                    t.date.isSmallerOrEqualValue(end),
              )
              ..orderBy([
                (t) =>
                    OrderingTerm(expression: t.date, mode: OrderingMode.desc),
              ]))
            .get();
    return rows.map(TransactionModel.fromDrift).toList();
  }

  @override
  Future<List<TransactionModel>> getTransactionsByDateRange(
    DateTime from,
    DateTime to,
  ) async {
    final rows =
        await (_db.select(_db.transactions)
              ..where(
                (t) =>
                    t.date.isBiggerOrEqualValue(from) &
                    t.date.isSmallerOrEqualValue(to),
              )
              ..orderBy([
                (t) =>
                    OrderingTerm(expression: t.date, mode: OrderingMode.desc),
              ]))
            .get();
    return rows.map(TransactionModel.fromDrift).toList();
  }

  @override
  Stream<List<TransactionModel>> watchTodayTransactions() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
    return (_db.select(_db.transactions)
          ..where(
            (t) =>
                t.date.isBiggerOrEqualValue(start) &
                t.date.isSmallerOrEqualValue(end),
          )
          ..orderBy([
            (t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc),
          ]))
        .watch()
        .map((rows) => rows.map(TransactionModel.fromDrift).toList());
  }

  @override
  Stream<void> watchTransactionChanges() => _db
      .tableUpdates(TableUpdateQuery.onTable(_db.transactions))
      .map<void>((_) {});

  @override
  Future<void> markSynced(String txId) =>
      (_db.update(_db.transactions)..where((t) => t.txId.equals(txId))).write(
        TransactionsCompanion(
          isSynced: const Value(true),
          syncedAt: Value(DateTime.now()),
        ),
      );

  @override
  Future<List<TransactionModel>> getUnsyncedTransactions() async {
    final rows = await (_db.select(
      _db.transactions,
    )..where((t) => t.isSynced.equals(false))).get();
    return rows.map(TransactionModel.fromDrift).toList();
  }

  @override
  Future<void> addToSyncQueue({
    required String itemId,
    required String collectionPath,
    required Map<String, dynamic> data,
    required SyncOperation operation,
  }) => _db
      .into(_db.syncQueue)
      .insert(
        SyncQueueCompanion(
          itemId: Value(itemId),
          collectionPath: Value(collectionPath),
          data: Value(jsonEncode(data)),
          operation: Value(operation),
          createdAt: Value(DateTime.now()),
        ),
      );

  @override
  Future<List<TransactionModel>> getBySourceBillId(int billId) async {
    final rows = await (_db.select(
      _db.transactions,
    )..where((t) => t.sourceBillId.equals(billId))).get();
    return rows.map(TransactionModel.fromDrift).toList();
  }

  @override
  Future<void> deleteBySourceBillId(int billId) => (_db.delete(
    _db.transactions,
  )..where((t) => t.sourceBillId.equals(billId))).go();

  @override
  Future<bool> updateSplitTxWithQueue(
    TransactionModel edit, {
    required String uid,
    required void Function() ensureSession,
  }) => _db.transaction(() async {
    Future<Transaction?> baca() => (_db.select(
      _db.transactions,
    )..where((t) => t.txId.equals(edit.id))).getSingleOrNull();
    if (await baca() == null) return false; // V4 — tak pernah dihidupkan lagi
    final splitId = edit.id.substring(kSplitTxIdPrefix.length);
    final split = await (_db.select(
      _db.splits,
    )..where((s) => s.id.equals(splitId))).getSingleOrNull();
    // E9 — nominal/tanggal/tipe milik split SELAMA split itu bisa dibuka.
    // Dangling / tak-bisa-dibuka (E11) → pengguna boleh memperbaiki nominal.
    final terkunci = split != null && split.payloadState == 0;
    await (_db.update(
      _db.transactions,
    )..where((t) => t.txId.equals(edit.id))).write(
      terkunci
          ? TransactionsCompanion(
              category: Value(edit.category),
              note: Value(edit.note),
              updatedAt: Value(edit.updatedAt),
              isSynced: const Value(false),
            )
          : edit.toDriftCompanion().copyWith(
              // Kolom yang TAK PERNAH boleh ditulis dari sheet.
              txId: const Value.absent(),
              createdAt: const Value.absent(),
              sourceSplitId: const Value.absent(),
              isFixed: const Value.absent(),
              sourceBillId: const Value.absent(),
              syncedAt: const Value.absent(),
              isSynced: const Value(false),
            ),
    );
    final hasil = TransactionModel.fromDrift((await baca())!);
    await _antreSplit(
      txId: hasil.id,
      uid: uid,
      data: hasil.toFirestore(), // = isi baris sebenarnya (baca ulang)
      operation: SyncOperation.update,
    );
    ensureSession(); // K4 — terakhir, di dalam transaksi
    return true;
  });

  @override
  Future<void> deleteSplitTxWithQueue(
    String txId, {
    required String uid,
    required void Function() ensureSession,
  }) => _db.transaction(() async {
    await (_db.delete(
      _db.transactions,
    )..where((t) => t.txId.equals(txId))).go();
    await _antreSplit(
      txId: txId,
      uid: uid,
      data: const {},
      operation: SyncOperation.delete,
    );
    ensureSession(); // K4 — terakhir, di dalam transaksi
  });

  /// Item antrean jalur `split_*`. Sengaja bukan [addToSyncQueue] yang berdiri
  /// sendiri: pemanggil WAJIB sudah di dalam `_db.transaction` yang sama dengan
  /// tulisan barisnya, supaya `isSynced = false` & antrean tak pernah terpisah.
  Future<void> _antreSplit({
    required String txId,
    required String uid,
    required Map<String, dynamic> data,
    required SyncOperation operation,
  }) => _db
      .into(_db.syncQueue)
      .insert(
        SyncQueueCompanion(
          itemId: Value(txId),
          collectionPath: Value('users/$uid/transactions/$txId'),
          data: Value(jsonEncode(data)),
          operation: Value(operation),
          createdAt: Value(DateTime.now()),
        ),
      );
}
