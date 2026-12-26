import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:penyintas_app/core/constants/split_link.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_links.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

abstract class TransactionLocalDataSource {
  /// Identitas cloud goal dan tagihannya diisi di sini ([withCloudLinks]), jadi
  /// pemanggil WAJIB sudah di dalam transaksi Drift bersama antreannya.
  Future<void> saveTransaction(TransactionModel model);

  /// Jumlah baris yang berubah; 0 = transaksinya sudah tidak ada. Tidak pernah
  /// menulis `createdAt`, tautan split dan tagihan, atau `syncedAt`, dan selalu
  /// menandai barisnya belum terkirim. Tautan goal: lihat [_kolomForm].
  Future<int> updateTransaction(
    TransactionModel model, {
    bool goalChanged = false,
  });
  Future<TransactionModel?> findById(String txId);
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
    bool goalChanged = false,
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
  Future<void> saveTransaction(TransactionModel model) async {
    final tertaut = await withCloudLinks(_db, model);
    await _db
        .into(_db.transactions)
        .insertOnConflictUpdate(tertaut.toDriftCompanion());
  }

  @override
  Future<int> updateTransaction(
    TransactionModel model, {
    bool goalChanged = false,
  }) async =>
      (_db.update(_db.transactions)..where((t) => t.txId.equals(model.id)))
          .write(await _kolomForm(model, goalChanged: goalChanged));

  /// Kolom yang boleh ditulis dari form ubah; yang absen tidak pernah berasal
  /// dari sana.
  ///
  /// Tautan goal: pengeluaran selalu dilepas; pemasukan hanya ditulis bila
  /// pengguna mengubahnya. Form yang basi, atau goal yang belum ada di HP ini,
  /// tidak boleh menghapus tautan yang tidak disentuh.
  Future<TransactionsCompanion> _kolomForm(
    TransactionModel model, {
    required bool goalChanged,
  }) async {
    var goalId = const Value<int?>.absent();
    var goalCloudId = const Value<String?>.absent();
    if (model.type == TransactionType.expense || goalChanged) {
      goalId = const Value(null);
      goalCloudId = const Value(null);
      final dipilih = model.goalId;
      if (model.type == TransactionType.income && dipilih != null) {
        final goal = await cloudIdOfGoal(_db, dipilih);
        // Goal yang keburu dihapus = tanpa tautan, bukan kembali ke yang lama.
        if (goal.exists) {
          goalId = Value(dipilih);
          goalCloudId = Value(goal.cloudId);
        }
      }
    }
    return model.toDriftCompanion().copyWith(
      txId: const Value.absent(),
      createdAt: const Value.absent(),
      sourceSplitId: const Value.absent(),
      sourceBillId: const Value.absent(),
      sourceBillCloudId: const Value.absent(),
      syncedAt: const Value.absent(),
      isSynced: const Value(false),
      goalId: goalId,
      goalCloudId: goalCloudId,
    );
  }

  @override
  Future<TransactionModel?> findById(String txId) async {
    final row = await (_db.select(
      _db.transactions,
    )..where((t) => t.txId.equals(txId))).getSingleOrNull();
    return row == null ? null : TransactionModel.fromDrift(row);
  }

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
    bool goalChanged = false,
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
          : (await _kolomForm(
              edit,
              goalChanged: goalChanged,
            )).copyWith(isFixed: const Value.absent()),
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

  /// Item antrean jalur `split_*`. Pemanggil
  /// WAJIB sudah di dalam `_db.transaction` yang sama dengan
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
