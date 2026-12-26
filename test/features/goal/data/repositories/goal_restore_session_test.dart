import 'dart:async';

import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/goal/data/datasources/goal_local_datasource.dart';
import 'package:penyintas_app/features/goal/data/datasources/goal_remote_datasource.dart';
import 'package:penyintas_app/features/goal/data/models/goal_model.dart';
import 'package:penyintas_app/features/goal/data/repositories/goal_repository_impl.dart';

import '../../../../helpers/antrean.dart';
import '../../../../helpers/penulis.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Network extends Mock implements NetworkInfo {}

class _Remote extends Mock implements GoalRemoteDatasource {}

/// Tarikan yang selesai sesudah sesinya berakhir tidak boleh menulis apa pun.
/// Sapuan logout terjadi SEBELUM `signOut`, jadi tanpa penjaga jawaban yang
/// tiba di jeda itu mengisi database kosong dan diadopsi akun berikutnya.
void main() {
  late AppDatabase db;
  late SessionGuard sesi;
  late _Auth auth;
  late _Remote remote;
  late GoalRepositoryImpl repo;

  final model = GoalModel(
    firestoreId: 'fid-1',
    title: 'Pulang kampung',
    targetAmount: 1500000,
    targetDate: DateTime(2026, 12, 31),
    isCompleted: false,
    createdAt: DateTime(2026, 7, 5),
    updatedAt: DateTime(2026, 7, 5),
  );

  GoalModel buat(String id) => GoalModel(
    firestoreId: id,
    title: 'Tujuan $id',
    targetAmount: 1500000,
    targetDate: DateTime(2026, 12, 31),
    isCompleted: false,
    createdAt: DateTime(2026, 7, 5),
    updatedAt: DateTime(2026, 7, 5),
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
    repo = GoalRepositoryImpl(
      local: GoalLocalDatasourceImpl(db),
      remote: remote,
      networkInfo: network,
      outbox: penulis(db, auth),
      session: sesi,
    );
  });
  tearDown(() => db.close());

  test('jawaban server tiba sesudah sapuan → tabel tetap kosong', () async {
    final jawaban = Completer<List<GoalModel>>();
    when(() => remote.getGoals()).thenAnswer((_) => jawaban.future);

    final f = repo.syncGoalsFromRemote();
    await pumpEventQueue();
    verify(() => remote.getGoals()).called(1);
    await db.clearAllLocalData();
    jawaban.complete([model]);

    final hasil = await f;
    expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
    expect(await db.select(db.goals).get(), isEmpty);
  });

  test('sesi berganti di tengah transaksi → rollback', () async {
    // Cek hanya di AWAL transaksi tidak cukup: penjaga harus langkah terakhir.
    await expectLater(
      GoalLocalDatasourceImpl(db).upsertFromRemote(
        [model],
        uid: 'u1',
        pendingBefore: const {},
        ensureCurrent: () => throw const SessionChangedException(),
      ),
      throwsA(isA<SessionChangedException>()),
    );
    expect(await db.select(db.goals).get(), isEmpty);
  });

  test('sesi berganti sesudah penulisan dimulai → tetap ditolak', () async {
    // Cek sekali di luar transaksi akan lolos di sini (TOCTOU, lih. T10.18).
    final token = sesi.capture()!;
    final f = GoalLocalDatasourceImpl(db).upsertFromRemote(
      [model],
      uid: 'u1',
      pendingBefore: const {},
      ensureCurrent: () => sesi.ensureCurrent(token),
    );
    db.sessionEpoch++;
    await expectLater(f, throwsA(isA<SessionChangedException>()));
    expect(await db.select(db.goals).get(), isEmpty);
  });

  test('sesi tersegel → tidak menarik', () async {
    await db.clearAllLocalData();
    final hasil = await repo.syncGoalsFromRemote();
    expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
    verifyNever(() => remote.getGoals());
  });

  test('dihapus, delete masih antre → tidak muncul lagi', () async {
    await sisipAntrean(db, 'users/u1/goals/x1', SyncOperation.delete);
    when(
      () => remote.getGoals(),
    ).thenAnswer((_) async => [buat('x1'), buat('x2')]);

    await repo.syncGoalsFromRemote();

    final baris = await db.select(db.goals).get();
    expect(baris.map((r) => r.firestoreId), ['x2']);
  });

  test('masuk antrean selagi server menjawab → dilewati', () async {
    final jawaban = Completer<List<GoalModel>>();
    when(() => remote.getGoals()).thenAnswer((_) => jawaban.future);
    final f = repo.syncGoalsFromRemote();
    await pumpEventQueue();
    await sisipAntrean(db, 'users/u1/goals/x1', SyncOperation.delete);
    jawaban.complete([buat('x1')]);
    await f;
    expect(await db.select(db.goals).get(), isEmpty);
  });

  test('delete terkirim selagi server menjawab → tetap tidak muncul', () async {
    await sisipAntrean(db, 'users/u1/goals/x1', SyncOperation.delete);
    final jawaban = Completer<List<GoalModel>>();
    when(() => remote.getGoals()).thenAnswer((_) => jawaban.future);
    final f = repo.syncGoalsFromRemote();
    await pumpEventQueue();
    await db.delete(db.syncQueue).go();
    jawaban.complete([buat('x1')]);
    await f;
    expect(await db.select(db.goals).get(), isEmpty);
  });
}
