import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_local_datasource.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_remote_datasource.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/data/repositories/bill_repository_impl.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

import '../../../../helpers/penulis.dart';

class _Remote extends Mock implements BillRemoteDatasource {}

class _Network extends Mock implements NetworkInfo {}

void main() {
  late AppDatabase db;
  late BillLocalDatasourceImpl local;
  late BillRepositoryImpl repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final auth = authDengan('u1');
    local = BillLocalDatasourceImpl(db);
    repo = BillRepositoryImpl(
      local: local,
      transactions: TransactionLocalDataSourceImpl(db),
      remote: _Remote(),
      networkInfo: _Network(),
      outbox: penulis(db, auth),
      session: SessionGuard(db: db, auth: auth),
    );
  });
  tearDown(() => db.close());

  Future<BillEntity> tagihan() async =>
      (await local.findEntityById((await db.select(db.bills).getSingle()).id))!;

  Future<BillEntity> sisipTagihan({
    Recurrence recurrence = Recurrence.monthly,
  }) async {
    await local.createBill(
      BillModel(
        name: 'Kos',
        estimatedAmount: 750000,
        category: 'housing',
        isFixedNeed: true,
        dueDate: DateTime(2026, 8, 5),
        recurrence: recurrence,
        installmentsPaid: 0,
        dueDayOfMonth: recurrence == Recurrence.none ? null : 5,
        reminderEnabled: true,
        status: BillStatus.active,
        createdAt: DateTime(2026, 7),
        updatedAt: DateTime(2026, 7),
      ),
    );
    return tagihan();
  }

  TransactionEntity txn(String id) => TransactionEntity(
    id: id,
    amount: 750000,
    category: 'housing',
    type: TransactionType.expense,
    date: DateTime(2026, 8, 5),
    isFixed: false,
    isSynced: false,
    createdAt: DateTime(2026, 8, 5),
    updatedAt: DateTime(2026, 8, 5),
    sourceBillId: 1,
  );

  Future<List<(String, SyncOperation)>> antrean() async => [
    for (final q in await (db.select(
      db.syncQueue,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).get())
      (q.collectionPath.replaceFirst('users/u1/', ''), q.operation),
  ];
  Failure? gagal(Either<Failure, dynamic> r) => r.fold((f) => f, (_) => null);

  Future<BillProgress> bayar(BillEntity b, {TransactionEntity? t}) async =>
      (await repo.payBill(
        billId: b.id,
        seen: BillProgress.of(b),
        transaction: t,
      )).getOrElse(() => fail('bayar gagal'));

  test('bayar → transaksi ada, tagihan maju, dua item antrean', () async {
    final b = await sisipTagihan();
    final sesudah = await bayar(b, t: txn('t1'));
    expect((await tagihan()).dueDate, DateTime(2026, 9, 5));
    expect(sesudah, BillProgress.of(await tagihan()));
    expect((await db.select(db.transactions).getSingle()).txId, 't1');
    expect(await antrean(), [
      ('transactions/t1', SyncOperation.create),
      ('bills/${b.cloudId}', SyncOperation.update),
    ]);
  });

  test('bayar tagihan tanpa cloudId → transaksi dan tagihan memakai id yang '
      'sama', () async {
    final b = await sisipTagihan();
    await db.update(db.bills).write(const BillsCompanion(cloudId: Value(null)));
    await bayar(b, t: txn('t1'));
    final id = (await db.select(db.bills).getSingle()).cloudId;
    expect(id, isNotEmpty);
    expect(
      (await db.select(db.transactions).getSingle()).sourceBillCloudId,
      id,
    );
    expect((await antrean()).last, ('bills/$id', SyncOperation.update));
  });

  test('bayar tanpa transaksi → hanya tagihan', () async {
    final b = await sisipTagihan();
    await bayar(b);
    expect(await db.select(db.transactions).get(), isEmpty);
    expect(await antrean(), [('bills/${b.cloudId}', SyncOperation.update)]);
  });

  test('dua bayar bersamaan dengan seen sama → satu berhasil, satu '
      'BillChangedFailure', () async {
    final b = await sisipTagihan();
    final hasil = await Future.wait([
      for (final id in ['t1', 't2'])
        repo.payBill(
          billId: b.id,
          seen: BillProgress.of(b),
          transaction: txn(id),
        ),
    ]);
    expect(hasil.where((h) => h.isRight()), hasLength(1));
    expect(hasil.map(gagal).nonNulls.single, isA<BillChangedFailure>());
    expect(await db.select(db.transactions).get(), hasLength(1));
    expect((await tagihan()).dueDate, DateTime(2026, 9, 5));
  });

  test('bayar tagihan yang sudah dihapus → BillChangedFailure', () async {
    final b = await sisipTagihan();
    await db.delete(db.bills).go();
    final r = await repo.payBill(
      billId: b.id,
      seen: BillProgress.of(b),
      transaction: txn('t1'),
    );
    expect(gagal(r), isA<BillChangedFailure>());
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  test('memajukan tagihan gagal → transaksi tidak tersimpan', () async {
    final b = await sisipTagihan();
    await db.customStatement(
      'CREATE TRIGGER gagal BEFORE UPDATE ON bills '
      "BEGIN SELECT RAISE(ABORT, 'uji'); END",
    );
    final r = await repo.payBill(
      billId: b.id,
      seen: BillProgress.of(b),
      transaction: txn('t1'),
    );
    expect(gagal(r), isA<CacheFailure>());
    expect(await db.select(db.transactions).get(), isEmpty);
    expect(await antrean(), isEmpty);
  });

  test('tagihan sekali jalan → status completed ikut terkirim', () async {
    final b = await sisipTagihan(recurrence: Recurrence.none);
    await bayar(b);
    final q = await db.select(db.syncQueue).getSingle();
    expect((jsonDecode(q.data) as Map)['status'], 'completed');
  });

  test('urungkan → tagihan persis semula, transaksi hilang, antrean berisi '
      'delete', () async {
    final b = await sisipTagihan();
    final sesudah = await bayar(b, t: txn('t1'));
    final hasil = await repo.undoBillPayment(
      billId: b.id,
      expected: sesudah,
      restoreTo: BillProgress.of(b),
      txId: 't1',
    );
    expect(hasil.isRight(), isTrue);
    expect(BillProgress.of(await tagihan()), BillProgress.of(b));
    expect(await db.select(db.transactions).get(), isEmpty);
    expect((await antrean()).skip(2), [
      ('transactions/t1', SyncOperation.delete),
      ('bills/${b.cloudId}', SyncOperation.update),
    ]);
  });

  test('urungkan setelah tagihan diubah → BillChangedFailure, tidak ada yang '
      'berubah', () async {
    final b = await sisipTagihan();
    final sesudah = await bayar(b, t: txn('t1'));
    await db
        .update(db.bills)
        .write(BillsCompanion(dueDate: Value(DateTime(2026, 9, 20))));
    final sebelum = await antrean();
    final hasil = await repo.undoBillPayment(
      billId: b.id,
      expected: sesudah,
      restoreTo: BillProgress.of(b),
      txId: 't1',
    );
    expect(gagal(hasil), isA<BillChangedFailure>());
    expect((await tagihan()).dueDate, DateTime(2026, 9, 20));
    expect(await db.select(db.transactions).get(), hasLength(1));
    expect(await antrean(), sebelum);
  });

  test('urungkan, tagihan sudah dihapus → BillChangedFailure, transaksi '
      'tetap', () async {
    final b = await sisipTagihan();
    final sesudah = await bayar(b, t: txn('t1'));
    await db.delete(db.bills).go();
    final hasil = await repo.undoBillPayment(
      billId: b.id,
      expected: sesudah,
      restoreTo: BillProgress.of(b),
      txId: 't1',
    );
    expect(gagal(hasil), isA<BillChangedFailure>());
    expect(await db.select(db.transactions).get(), hasLength(1));
  });

  test('urungkan, transaksi sudah dihapus pengguna → berhasil', () async {
    final b = await sisipTagihan();
    final sesudah = await bayar(b, t: txn('t1'));
    await db.delete(db.transactions).go();
    final hasil = await repo.undoBillPayment(
      billId: b.id,
      expected: sesudah,
      restoreTo: BillProgress.of(b),
      txId: 't1',
    );
    expect(hasil.isRight(), isTrue);
    expect(BillProgress.of(await tagihan()), BillProgress.of(b));
  });

  test('form ubah yang dibuka sebelum bayar → ditolak sesudah bayar', () async {
    final b = await sisipTagihan();
    final model = (await local.findById(b.id))!;
    await bayar(b);
    final hasil = await repo.updateBill(
      id: b.id,
      seen: BillProgress.of(b),
      model: model,
    );
    expect(gagal(hasil), isA<BillChangedFailure>());
    expect((await tagihan()).dueDate, DateTime(2026, 9, 5));
  });
}
