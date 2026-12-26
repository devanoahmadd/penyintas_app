import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_links.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/data/repositories/transaction_repository_impl.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

import '../../../../helpers/penulis.dart';

TransactionEntity _tx(
  String id, {
  int amount = 50000,
  String category = 'food',
  String? note,
  bool isSynced = false,
  bool isFixed = false,
  DateTime? createdAt,
  int? goalId,
  int? sourceBillId,
  String? sourceSplitId,
  TransactionType type = TransactionType.expense,
  String? goalCloudId,
  String? sourceBillCloudId,
}) => TransactionEntity(
  id: id,
  amount: amount,
  category: category,
  type: type,
  note: note,
  date: DateTime(2026, 9, 3),
  isFixed: isFixed,
  isSynced: isSynced,
  createdAt: createdAt ?? DateTime(2026, 9, 3),
  updatedAt: DateTime(2026, 9, 4),
  goalId: goalId,
  sourceBillId: sourceBillId,
  sourceSplitId: sourceSplitId,
  goalCloudId: goalCloudId,
  sourceBillCloudId: sourceBillCloudId,
);

void main() {
  late AppDatabase db;
  late AuthTiruan auth;
  late TransactionLocalDataSourceImpl local;
  late TransactionRepositoryImpl repo;
  late int flush;
  late List<String> dicatat;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = authDengan('u1');
    local = TransactionLocalDataSourceImpl(db);
    flush = 0;
    dicatat = [];
    void catat(Object e, StackTrace _) => dicatat.add('$e');
    Future<void> kirim() async => flush++;
    repo = TransactionRepositoryImpl(
      localDataSource: local,
      outbox: penulis(db, auth, requestFlush: kirim, recordError: catat),
      requestFlush: kirim,
      session: SessionGuard(db: db, auth: auth),
      recordError: catat,
    );
  });
  tearDown(() => db.close());

  Future<List<SyncQueueData>> antrean() =>
      (db.select(db.syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  Future<Transaction?> baris(String id) => (db.select(
    db.transactions,
  )..where((t) => t.txId.equals(id))).getSingleOrNull();
  Future<void> sisip(TransactionEntity e) =>
      local.saveTransaction(TransactionModel.fromEntity(e));
  Future<int> sisipGoal({int? id, String? firestoreId}) => db
      .into(db.goals)
      .insert(
        GoalsCompanion.insert(
          id: id == null ? const Value.absent() : Value(id),
          title: 'Laptop',
          targetAmount: 1000,
          targetDate: DateTime(2027),
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
          firestoreId: Value(firestoreId),
        ),
      );
  Future<Map<String, dynamic>> isiAntrean(String id) async =>
      jsonDecode(
            (await antrean())
                .lastWhere((q) => q.collectionPath.endsWith('/$id'))
                .data,
          )
          as Map<String, dynamic>;

  test('tambah dengan goal → baris dan antrean memuat id cloud goal '
      'itu', () async {
    final g = await sisipGoal(firestoreId: 'g-uuid');
    await repo.addTransaction(_tx('a', goalId: g));
    expect((await baris('a'))!.goalCloudId, 'g-uuid');
    expect((await isiAntrean('a'))['goalCloudId'], 'g-uuid');
  });

  test('goal tanpa id cloud → tautan cloud kosong, tercatat, goal tidak diberi '
      'id', () async {
    for (final kosong in [null, '']) {
      await db.delete(db.goals).go();
      final g = await sisipGoal(firestoreId: kosong);
      final galat = <Object>[];
      final hasil = await withCloudLinks(
        db,
        TransactionModel.fromEntity(_tx('a', goalId: g, goalCloudId: 'g-basi')),
        recordError: (e, _) => galat.add(e),
      );
      expect([hasil.goalId, hasil.goalCloudId], [g, null]);
      expect(galat.single, isA<StateError>());
      expect((await db.select(db.goals).getSingle()).firestoreId, kosong);
    }
  });

  test('goal sudah tidak ada → transaksi tersimpan tanpa tautan', () async {
    expect(
      await repo.addTransaction(_tx('a', goalId: 99)),
      const Right<Failure, void>(null),
    );
    final r = (await baris('a'))!;
    expect([r.goalId, r.goalCloudId], [null, null]);
  });

  test('nomor lokal kosong atau barisnya tidak ada → id cloud model '
      'dipertahankan', () async {
    await repo.addTransaction(
      _tx('a', goalCloudId: 'g-lain', sourceBillCloudId: 'b-lain'),
    );
    await repo.addTransaction(
      _tx(
        'b',
        goalId: 99,
        goalCloudId: 'g-lain',
        sourceBillId: 99,
        sourceBillCloudId: 'b-lain',
      ),
    );
    for (final id in ['a', 'b']) {
      final r = (await baris(id))!;
      expect(
        [r.goalId, r.goalCloudId, r.sourceBillCloudId],
        [null, 'g-lain', 'b-lain'],
      );
    }
  });

  test('tagihan sudah tidak ada → sourceBillId dipertahankan', () async {
    await repo.addTransaction(_tx('a', sourceBillId: 99));
    expect((await baris('a'))!.sourceBillId, 99);
  });

  test('tambah → baris isSynced false dan item create berisi data yang '
      'sama', () async {
    await sisipGoal(id: 7, firestoreId: 'g-7');
    expect(
      await repo.addTransaction(_tx('a', note: 'soto', goalId: 7)),
      const Right<Failure, void>(null),
    );
    final r = (await baris('a'))!;
    expect(r.isSynced, isFalse);
    final q = (await antrean()).single;
    expect(
      (q.itemId, q.collectionPath, q.operation),
      ('a', 'users/u1/transactions/a', SyncOperation.create),
    );
    expect(jsonDecode(q.data), TransactionModel.fromDrift(r).toFirestore());
    expect(r.goalId, 7);
    expect((jsonDecode(q.data) as Map)['goalCloudId'], 'g-7');
    expect(flush, 1);
  });

  group('ubah: tautan goal hanya ditulis bila pengguna mengubahnya', () {
    const income = TransactionType.income;

    test('goal belum ada di HP ini, catatan diubah → identitas cloud '
        'bertahan', () async {
      await sisip(_tx('a', type: income, goalCloudId: 'g-lain'));
      await repo.updateTransaction(_tx('a', type: income, note: 'baru'));
      expect((await baris('a'))!.goalCloudId, 'g-lain');
      expect((await isiAntrean('a'))['goalCloudId'], 'g-lain');
    });

    test('form basi: goal ditautkan sesudah form dibuka → tetap '
        'tertaut', () async {
      final g = await sisipGoal(firestoreId: 'g-uuid');
      await sisip(_tx('a', type: income, goalId: g));
      await repo.updateTransaction(_tx('a', type: income, note: 'baru'));
      final r = (await baris('a'))!;
      expect([r.goalId, r.goalCloudId, r.note], [g, 'g-uuid', 'baru']);
    });

    test('pengguna memilih "tanpa goal" → keduanya kosong', () async {
      final g = await sisipGoal(firestoreId: 'g-uuid');
      await sisip(_tx('a', type: income, goalId: g));
      await repo.updateTransaction(_tx('a', type: income), goalChanged: true);
      final r = (await baris('a'))!;
      expect([r.goalId, r.goalCloudId], [null, null]);
      expect(await isiAntrean('a'), containsPair('goalCloudId', null));
    });

    test('pengguna memilih goal lain → keduanya milik goal baru', () async {
      final lama = await sisipGoal(firestoreId: 'g-lama');
      final baru = await sisipGoal(firestoreId: 'g-baru');
      await sisip(_tx('a', type: income, goalId: lama));
      await repo.updateTransaction(
        _tx('a', type: income, goalId: baru),
        goalChanged: true,
      );
      final r = (await baris('a'))!;
      expect([r.goalId, r.goalCloudId], [baru, 'g-baru']);
    });

    test('goal yang dipilih keburu dihapus → tersimpan tanpa tautan, bukan '
        'dengan goal lama', () async {
      final lama = await sisipGoal(firestoreId: 'g-lama');
      await sisip(_tx('a', type: income, goalId: lama));
      expect(
        await repo.updateTransaction(
          _tx('a', type: income, goalId: 99, goalCloudId: 'g-lama'),
          goalChanged: true,
        ),
        const Right<Failure, void>(null),
      );
      final r = (await baris('a'))!;
      expect([r.goalId, r.goalCloudId], [null, null]);
    });

    test('diubah menjadi pengeluaran → keduanya kosong, tautan tagihan '
        'utuh', () async {
      final g = await sisipGoal(firestoreId: 'g-uuid');
      await sisip(
        _tx('a', type: income, goalId: g, sourceBillCloudId: 'b-uuid'),
      );
      await repo.updateTransaction(_tx('a'), goalChanged: true);
      final r = (await baris('a'))!;
      expect(
        [r.goalId, r.goalCloudId, r.sourceBillCloudId],
        [null, null, 'b-uuid'],
      );
    });

    test('pengeluaran yang masih bertaut goal → lepas walau goal tidak '
        'disentuh', () async {
      final g = await sisipGoal(firestoreId: 'g-uuid');
      await sisip(_tx('a', goalId: g));
      await repo.updateTransaction(_tx('a', goalId: g, note: 'baru'));
      final r = (await baris('a'))!;
      expect([r.goalId, r.goalCloudId], [null, null]);
    });
  });

  test('entity isSynced true → tetap tersimpan false', () async {
    await repo.addTransaction(_tx('a', isSynced: true));
    expect((await baris('a'))!.isSynced, isFalse);
    await local.saveTransaction(
      TransactionModel.fromEntity(_tx('b', isSynced: true)),
    );
    await repo.updateTransaction(_tx('b', isSynced: true));
    expect((await baris('b'))!.isSynced, isFalse);
  });

  test('ubah transaksi yang sudah dihapus → Left, baris tidak muncul, antrean '
      'tidak bertambah', () async {
    expect(
      await repo.updateTransaction(_tx('a')),
      const Left<Failure, void>(CacheFailure()),
    );
    expect(await baris('a'), isNull);
    expect(await antrean(), isEmpty);
    expect(flush, 0);
  });

  test('ubah tidak menghapus sourceBillId, sourceSplitId, dan createdAt; item '
      'berisi baris tersimpan', () async {
    await sisip(
      _tx('a', sourceBillId: 9, sourceSplitId: 's9', createdAt: DateTime(2020)),
    );
    await repo.updateTransaction(
      _tx('a', amount: 700, category: 'transport', isFixed: true),
    );
    final r = (await baris('a'))!;
    expect(
      [r.amount, r.category, r.isFixed, r.sourceBillId, r.createdAt],
      [700, 'transport', true, 9, DateTime(2020)],
    );
    final q = (await antrean()).single;
    expect(q.operation, SyncOperation.update);
    expect(jsonDecode(q.data), TransactionModel.fromDrift(r).toFirestore());
    expect((jsonDecode(q.data) as Map)['sourceSplitId'], 's9');
  });

  test('ubah hanya menyentuh baris itu', () async {
    await sisip(_tx('a'));
    await sisip(_tx('b'));
    final b = await baris('b');
    await repo.updateTransaction(_tx('a', amount: 1));
    expect(await baris('b'), b);
  });

  test('tambah lalu hapus sebelum terkirim → antrean create, delete '
      'berurutan', () async {
    await repo.addTransaction(_tx('a'));
    await repo.deleteTransaction('a');
    expect(await baris('a'), isNull);
    expect((await antrean()).map((q) => (q.operation, q.collectionPath)), [
      (SyncOperation.create, 'users/u1/transactions/a'),
      (SyncOperation.delete, 'users/u1/transactions/a'),
    ]);
  });

  test('tanpa login → NotSignedInFailure, baris tidak berubah', () async {
    await sisip(_tx('a'));
    when(() => auth.currentUser).thenReturn(null);
    const kiri = Left<Failure, void>(NotSignedInFailure());
    expect(await repo.addTransaction(_tx('b')), kiri);
    expect(await repo.updateTransaction(_tx('a', amount: 1)), kiri);
    expect(await repo.deleteTransaction('a'), kiri);
    expect((await baris('a'))!.amount, 50000);
    expect(await baris('b'), isNull);
    expect(await antrean(), isEmpty);
  });

  test('galat database memuat note → tersaring sebelum dicatat', () async {
    await db.customStatement(
      'CREATE TRIGGER gagal BEFORE INSERT ON transactions '
      "BEGIN SELECT RAISE(ABORT, 'disk'); END",
    );
    expect(
      await repo.addTransaction(_tx('a', note: 'Warung Bu Tini')),
      const Left<Failure, void>(CacheFailure()),
    );
    expect(dicatat.single, contains('SqliteException'));
    expect(dicatat.single, isNot(contains('Warung Bu Tini')));
  });

  test('deleteTransactionsBySourceBill → semua terhapus, satu item delete per '
      'transaksi, flush sekali', () async {
    await sisip(_tx('a', sourceBillId: 9));
    await sisip(_tx('b', sourceBillId: 9));
    await sisip(_tx('c', sourceBillId: 8));
    expect(
      await repo.deleteTransactionsBySourceBill(9),
      const Right<Failure, void>(null),
    );
    expect(await baris('a'), isNull);
    expect(await baris('b'), isNull);
    expect(await baris('c'), isNotNull);
    expect((await antrean()).map((q) => (q.operation, q.itemId)), [
      (SyncOperation.delete, 'a'),
      (SyncOperation.delete, 'b'),
    ]);
    expect(flush, 1);
  });
}
