import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/goal/data/datasources/goal_local_datasource.dart';
import 'package:penyintas_app/features/goal/data/datasources/goal_remote_datasource.dart';
import 'package:penyintas_app/features/goal/data/models/goal_model.dart';
import 'package:penyintas_app/features/goal/data/repositories/goal_repository_impl.dart';

import '../../../../helpers/penulis.dart';

class _Remote extends Mock implements GoalRemoteDatasource {}

class _Network extends Mock implements NetworkInfo {}

void main() {
  late AppDatabase db;
  late AuthTiruan auth;
  late _Remote remote;
  late _Network network;
  late GoalRepositoryImpl repo;
  late List<Object> tercatat;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = authDengan('u1');
    remote = _Remote();
    network = _Network();
    tercatat = [];
    when(() => network.isConnected).thenAnswer((_) async => true);
    repo = GoalRepositoryImpl(
      local: GoalLocalDatasourceImpl(db),
      remote: remote,
      networkInfo: network,
      outbox: penulis(db, auth, recordError: (e, _) => tercatat.add(e)),
      session: SessionGuard(db: db, auth: auth),
      recordError: (e, _) => tercatat.add(e),
    );
  });
  tearDown(() => db.close());

  Future<List<SyncQueueData>> antrean() =>
      (db.select(db.syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  Map<String, dynamic> isi(SyncQueueData q) =>
      jsonDecode(q.data) as Map<String, dynamic>;

  Future<Goal> buat() async {
    final r = await repo.createGoal(
      title: 'Pulang kampung',
      targetAmount: 1500000,
      targetDate: DateTime(2026, 12, 31),
    );
    expect(r, const Right<Failure, void>(null));
    return db.select(db.goals).getSingle();
  }

  /// Goal yang sudah terkirim: antreannya kosong.
  Future<Goal> goal() async {
    final g = await buat();
    await db.delete(db.syncQueue).go();
    return g;
  }

  final lama = DateTime(2026, 9, 3);
  Future<void> sisipTx(String id, {int? goalId, String? goalCloudId}) => db
      .into(db.transactions)
      .insert(
        TransactionsCompanion.insert(
          txId: id,
          amount: 100,
          category: 'income',
          type: 'income',
          date: lama,
          createdAt: lama,
          updatedAt: lama,
          isSynced: const Value(true),
          goalId: Value(goalId),
          goalCloudId: Value(goalCloudId),
        ),
      );
  Future<List<String>> jalurAntrean() async => [
    for (final q in await antrean()) q.collectionPath,
  ];
  Future<Transaction> tx(String id) =>
      (db.select(db.transactions)..where((t) => t.txId.equals(id))).getSingle();

  test('buat → item create goals/<firestoreId>', () async {
    final g = await buat();
    final q = (await antrean()).single;
    expect(
      (q.operation, q.collectionPath, q.itemId),
      (SyncOperation.create, 'users/u1/goals/${g.firestoreId}', g.firestoreId),
    );
    expect(isi(q)['title'], 'Pulang kampung');
    expect(isi(q)['isCompleted'], isFalse);
  });

  test('selesai → item update dengan isCompleted true', () async {
    final g = await goal();
    await repo.completeGoal(g.id);
    final q = (await antrean()).single;
    expect(
      (q.operation, q.collectionPath),
      (SyncOperation.update, 'users/u1/goals/${g.firestoreId}'),
    );
    expect(isi(q)['isCompleted'], isTrue);
  });

  test('selesai, firestoreId kosong → UUID dibuat, baris dan item memakai id '
      'yang sama', () async {
    final g = await goal();
    await db
        .update(db.goals)
        .write(const GoalsCompanion(firestoreId: Value(null)));
    await repo.completeGoal(g.id);
    final id = (await db.select(db.goals).getSingle()).firestoreId;
    expect(id, isNotEmpty);
    expect((await antrean()).single.collectionPath, 'users/u1/goals/$id');
  });

  test('hapus → tautan lokal lepas, satu item delete, tidak ada item '
      'transaksi', () async {
    final g = await goal();
    await sisipTx('a', goalId: g.id);
    expect(await repo.deleteGoal(g.id), const Right<Failure, void>(null));
    expect(await db.select(db.goals).get(), isEmpty);
    expect((await tx('a')).goalId, isNull);
    final q = (await antrean()).single;
    expect(
      (q.operation, q.collectionPath),
      (SyncOperation.delete, 'users/u1/goals/${g.firestoreId}'),
    );
  });

  test('hapus goal tanpa id cloud → hanya lokal', () async {
    final g = await goal();
    await db
        .update(db.goals)
        .write(const GoalsCompanion(firestoreId: Value(null)));
    expect(await repo.deleteGoal(g.id), const Right<Failure, void>(null));
    expect(await db.select(db.goals).get(), isEmpty);
    expect(await antrean(), isEmpty);
  });

  test('tautkan → transaksi isSynced false, updatedAt baru, item update memuat '
      'goalCloudId', () async {
    final g = await goal();
    await sisipTx('a');
    await sisipTx('b');
    expect(
      await repo.linkTransaction(txId: 'a', goalId: g.id),
      const Right<Failure, void>(null),
    );
    final a = await tx('a');
    expect([a.goalId, a.isSynced], [g.id, false]);
    expect(a.updatedAt.isAfter(lama), isTrue);
    expect((await tx('b')).isSynced, isTrue);
    final q = (await antrean()).single;
    expect(
      (q.operation, q.collectionPath),
      (SyncOperation.update, 'users/u1/transactions/a'),
    );
    expect(isi(q)['goalCloudId'], g.firestoreId);
    expect(isi(q)['updatedAt'], a.updatedAt.toIso8601String());
  });

  test('lepas → item update dengan goalCloudId null', () async {
    final g = await goal();
    await sisipTx('a', goalId: g.id);
    await repo.unlinkTransaction('a');
    final a = await tx('a');
    expect([a.goalId, a.isSynced], [null, false]);
    expect(a.updatedAt.isAfter(lama), isTrue);
    final q = (await antrean()).single;
    expect(q.operation, SyncOperation.update);
    expect(isi(q), containsPair('goalCloudId', null));
  });

  test('tautkan dan lepas menulis kedua kolom', () async {
    final g = await goal();
    await sisipTx('a');
    await repo.linkTransaction(txId: 'a', goalId: g.id);
    var a = await tx('a');
    expect([a.goalId, a.goalCloudId], [g.id, g.firestoreId]);
    expect(isi((await antrean()).last)['goalCloudId'], g.firestoreId);
    await repo.unlinkTransaction('a');
    a = await tx('a');
    expect([a.goalId, a.goalCloudId], [null, null]);
    expect(isi((await antrean()).last), containsPair('goalCloudId', null));
  });

  test('tautkan ke goal yang tidak ada → gagal, nol tulisan', () async {
    await sisipTx('a');
    final sebelum = await tx('a');
    final r = await repo.linkTransaction(txId: 'a', goalId: 99);
    expect(r.isLeft(), isTrue);
    expect(await tx('a'), sebelum);
    expect(await antrean(), isEmpty);
  });

  test('tautkan ke goal tanpa id cloud → nomor lokal saja, goal tidak diberi '
      'id', () async {
    final g = await goal();
    await db
        .update(db.goals)
        .write(const GoalsCompanion(firestoreId: Value(null)));
    await sisipTx('a', goalCloudId: 'g-basi');
    await repo.linkTransaction(txId: 'a', goalId: g.id);
    final a = await tx('a');
    expect([a.goalId, a.goalCloudId], [g.id, null]);
    expect((await db.select(db.goals).getSingle()).firestoreId, isNull);
  });

  test('hapus goal melepas juga baris yang hanya punya id cloud, tanpa antrean '
      'transaksi', () async {
    final g = await goal();
    await db
        .update(db.goals)
        .write(const GoalsCompanion(firestoreId: Value('g-uuid')));
    await sisipTx('a', goalId: g.id, goalCloudId: 'g-uuid');
    await sisipTx('b', goalCloudId: 'g-uuid');
    await sisipTx('c', goalCloudId: 'g-lain');
    await repo.deleteGoal(g.id);
    final (a, b, c) = (await tx('a'), await tx('b'), await tx('c'));
    expect([a.goalId, a.goalCloudId, b.goalCloudId], [null, null, null]);
    expect([a.isSynced, b.isSynced], [true, true]);
    expect([a.updatedAt, b.updatedAt], [lama, lama]);
    expect(c.goalCloudId, 'g-lain');
    expect(await jalurAntrean(), ['users/u1/goals/g-uuid']);
  });

  test('hapus goal yang id cloud-nya kosong → id cloud kosong tidak ikut '
      'dicocokkan', () async {
    final g = await goal();
    await db
        .update(db.goals)
        .write(const GoalsCompanion(firestoreId: Value('')));
    await sisipTx('a', goalId: 77, goalCloudId: '');
    await repo.deleteGoal(g.id);
    final a = await tx('a');
    expect([a.goalId, a.goalCloudId], [77, '']);
  });

  test('tautkan atau lepas transaksi yang tidak ada → Left, antrean '
      'kosong', () async {
    final g = await goal();
    for (final r in [
      await repo.linkTransaction(txId: 'x', goalId: g.id),
      await repo.unlinkTransaction('x'),
    ]) {
      expect(r.fold((f) => f, (_) => null), isA<CacheFailure>());
    }
    expect(await antrean(), isEmpty);
    // Keadaan wajar, bukan galat yang perlu dilaporkan.
    expect(tercatat, isEmpty);
  });

  test('offline maupun online → perilaku simpan sama, remote tidak '
      'dipanggil', () async {
    for (final online in [true, false]) {
      when(() => network.isConnected).thenAnswer((_) async => online);
      await db.delete(db.goals).go();
      await db.delete(db.syncQueue).go();
      final g = await buat();
      await repo.completeGoal(g.id);
      await repo.deleteGoal(g.id);
      expect((await antrean()).map((q) => q.operation), [
        SyncOperation.create,
        SyncOperation.update,
        SyncOperation.delete,
      ]);
    }
    verifyZeroInteractions(remote);
  });

  test('tanpa login → NotSignedInFailure, tidak ada yang tersimpan', () async {
    when(() => auth.currentUser).thenReturn(null);
    final r = await repo.createGoal(
      title: 'X',
      targetAmount: 1,
      targetDate: DateTime(2027),
    );
    expect(r, const Left<Failure, void>(NotSignedInFailure()));
    expect(await db.select(db.goals).get(), isEmpty);
  });

  group('syncGoalsFromRemote (pull-all-on-first-sync, KD-2)', () {
    final model = GoalModel(
      firestoreId: 'fid-1',
      title: 'Dari server',
      targetAmount: 1500000,
      targetDate: DateTime(2026, 12, 31),
      isCompleted: false,
      createdAt: DateTime(2026, 7, 5),
      updatedAt: DateTime(2026, 7, 5),
    );

    test('lokal sudah berisi → Right(0), remote TIDAK disentuh', () async {
      await goal();
      expect(await repo.syncGoalsFromRemote(), const Right<Failure, int>(0));
      verifyNever(() => remote.getGoals());
    });

    test('lokal kosong + offline → Right(0), remote TIDAK disentuh', () async {
      when(() => network.isConnected).thenAnswer((_) async => false);
      expect(await repo.syncGoalsFromRemote(), const Right<Failure, int>(0));
      verifyNever(() => remote.getGoals());
    });

    test('lokal kosong + online → pull semua, Right(n)', () async {
      when(() => remote.getGoals()).thenAnswer((_) async => [model]);
      expect(await repo.syncGoalsFromRemote(), const Right<Failure, int>(1));
      expect((await db.select(db.goals).getSingle()).title, 'Dari server');
      expect(await antrean(), isEmpty);
    });

    test('remote kosong → Right(0)', () async {
      when(() => remote.getGoals()).thenAnswer((_) async => const []);
      expect(await repo.syncGoalsFromRemote(), const Right<Failure, int>(0));
    });

    test('remote melempar ServerException → Left(ServerFailure)', () async {
      when(() => remote.getGoals()).thenThrow(const ServerException('boom'));
      final r = await repo.syncGoalsFromRemote();
      expect(r.fold((f) => f, (_) => null), isA<ServerFailure>());
    });
  });

  test('tarikan gagal ditulis → isi goal tidak ikut tercatat', () async {
    await db.customStatement(
      "CREATE TRIGGER gagal BEFORE INSERT ON goals "
      "BEGIN SELECT RAISE(ABORT, 'penuh'); END",
    );
    when(() => remote.getGoals()).thenAnswer(
      (_) async => [
        GoalModel(
          firestoreId: 'g1',
          title: 'Rahasia',
          targetAmount: 1,
          targetDate: lama,
          isCompleted: false,
          createdAt: lama,
          updatedAt: lama,
        ),
      ],
    );

    final r = await repo.syncGoalsFromRemote();

    expect(r.fold((f) => f, (_) => null), isA<CacheFailure>());
    expect(tercatat, hasLength(1));
    expect('${tercatat.single}', isNot(contains('Rahasia')));
  });
}
