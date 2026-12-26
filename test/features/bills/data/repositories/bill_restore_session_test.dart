import 'dart:async';

import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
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
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';

import '../../../../helpers/antrean.dart';
import '../../../../helpers/penulis.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Network extends Mock implements NetworkInfo {}

class _Remote extends Mock implements BillRemoteDatasource {}

/// Tarikan yang selesai sesudah sesinya berakhir tidak boleh menulis apa pun.
/// Sapuan logout terjadi SEBELUM `signOut`, jadi tanpa penjaga jawaban yang
/// tiba di jeda itu mengisi database kosong dan diadopsi akun berikutnya.
void main() {
  late AppDatabase db;
  late SessionGuard sesi;
  late _Auth auth;
  late _Remote remote;
  late BillRepositoryImpl repo;

  final model = BillModel(
    cloudId: 'c1',
    name: 'Kos Bu Tini',
    estimatedAmount: 750000,
    category: 'kos',
    isFixedNeed: true,
    dueDate: DateTime(2026, 8, 5),
    recurrence: Recurrence.monthly,
    installmentsPaid: 0,
    reminderEnabled: true,
    status: BillStatus.active,
    createdAt: DateTime(2026, 7),
    updatedAt: DateTime(2026, 7),
  );

  BillModel buat(String id) => BillModel(
    cloudId: id,
    name: 'Tagihan $id',
    estimatedAmount: 750000,
    category: 'kos',
    isFixedNeed: true,
    dueDate: DateTime(2026, 8, 5),
    recurrence: Recurrence.monthly,
    installmentsPaid: 0,
    reminderEnabled: true,
    status: BillStatus.active,
    createdAt: DateTime(2026, 7),
    updatedAt: DateTime(2026, 7),
  );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = _Auth();
    remote = _Remote();
    final user = _User();
    final network = _Network();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    sesi = SessionGuard(db: db, auth: auth);
    when(() => network.isConnected).thenAnswer((_) async => true);
    repo = BillRepositoryImpl(
      local: BillLocalDatasourceImpl(db),
      transactions: TransactionLocalDataSourceImpl(db),
      remote: remote,
      networkInfo: network,
      outbox: penulis(db, auth),
      session: sesi,
    );
  });
  tearDown(() => db.close());

  test('jawaban server tiba sesudah sapuan → tabel tetap kosong', () async {
    final jawaban = Completer<List<BillModel>>();
    when(() => remote.getBills()).thenAnswer((_) => jawaban.future);

    final f = repo.syncBillsFromRemote();
    await pumpEventQueue();
    verify(() => remote.getBills()).called(1);
    await db.clearAllLocalData();
    jawaban.complete([model]);

    final hasil = await f;
    expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
    expect(await db.select(db.bills).get(), isEmpty);
  });

  test('sesi berganti di tengah transaksi → rollback', () async {
    // Cek hanya di AWAL transaksi tidak cukup: penjaga harus langkah terakhir.
    await expectLater(
      BillLocalDatasourceImpl(db).upsertFromRemote(
        [model],
        uid: 'u1',
        pendingBefore: const {},
        ensureCurrent: () => throw const SessionChangedException(),
      ),
      throwsA(isA<SessionChangedException>()),
    );
    expect(await db.select(db.bills).get(), isEmpty);
  });

  test('sesi berganti sesudah penulisan dimulai → tetap ditolak', () async {
    // Cek sekali di luar transaksi akan lolos di sini (TOCTOU, lih. T10.18).
    final token = sesi.capture()!;
    final f = BillLocalDatasourceImpl(db).upsertFromRemote(
      [model],
      uid: 'u1',
      pendingBefore: const {},
      ensureCurrent: () => sesi.ensureCurrent(token),
    );
    db.sessionEpoch++;
    await expectLater(f, throwsA(isA<SessionChangedException>()));
    expect(await db.select(db.bills).get(), isEmpty);
  });

  test('sesi tersegel → tidak menarik', () async {
    await db.clearAllLocalData();
    final hasil = await repo.syncBillsFromRemote();
    expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
    verifyNever(() => remote.getBills());
  });

  test('dihapus, delete masih antre → tidak muncul lagi', () async {
    await sisipAntrean(db, 'users/u1/bills/x1', SyncOperation.delete);
    when(
      () => remote.getBills(),
    ).thenAnswer((_) async => [buat('x1'), buat('x2')]);

    await repo.syncBillsFromRemote();

    final baris = await db.select(db.bills).get();
    expect(baris.map((r) => r.cloudId), ['x2']);
  });

  test('masuk antrean selagi server menjawab → dilewati', () async {
    final jawaban = Completer<List<BillModel>>();
    when(() => remote.getBills()).thenAnswer((_) => jawaban.future);
    final f = repo.syncBillsFromRemote();
    await pumpEventQueue();
    await sisipAntrean(db, 'users/u1/bills/x1', SyncOperation.delete);
    jawaban.complete([buat('x1')]);
    await f;
    expect(await db.select(db.bills).get(), isEmpty);
  });

  test('delete terkirim selagi server menjawab → tetap tidak muncul', () async {
    await sisipAntrean(db, 'users/u1/bills/x1', SyncOperation.delete);
    final jawaban = Completer<List<BillModel>>();
    when(() => remote.getBills()).thenAnswer((_) => jawaban.future);
    final f = repo.syncBillsFromRemote();
    await pumpEventQueue();
    await db.delete(db.syncQueue).go();
    jawaban.complete([buat('x1')]);
    await f;
    expect(await db.select(db.bills).get(), isEmpty);
  });
}
