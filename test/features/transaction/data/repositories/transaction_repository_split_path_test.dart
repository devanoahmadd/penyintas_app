import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_remote_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/transaction/data/repositories/transaction_repository_impl.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

class _Remote extends Mock implements TransactionRemoteDataSource {}

class _Net extends Mock implements NetworkInfo {}

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _FakeModel extends Fake implements TransactionModel {}

/// Meniru sesi yang berganti (logout/ganti akun) TEPAT sebelum commit.
class _GuardBerganti extends SessionGuard {
  _GuardBerganti({required super.db, required super.auth});
  @override
  void ensureCurrent(SessionToken t) => throw const SessionChangedException();
}

/// Menjalankan [aksi] tepat SESUDAH insert `sync_queue` — sesudah semua
/// tulisan, sebelum commit. Satu-satunya titik yang membedakan cek sesi
/// "terakhir" dari cek sesi yang digeser ke awal/tengah transaksi (T12.21/22),
/// sekaligus cara menyuntik galat Drift sungguhan di tengah transaksi (T12.26/27).
class _SesudahAntre extends QueryInterceptor {
  void Function()? aksi;

  /// Mencegah test lolos diam-diam bila pemicunya tak pernah tercapai.
  bool terpicu = false;

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final hasil = await executor.runInsert(statement, args);
    final a = aksi;
    if (a != null && statement.contains('sync_queue')) {
      terpicu = true;
      a();
    }
    return hasil;
  }
}

TransactionEntity _tx(
  String id, {
  int amount = 30000,
  String category = 'food',
  String? note,
  TransactionType type = TransactionType.expense,
  DateTime? date,
  String? sourceSplitId,
  bool isFixed = false,
  bool isSynced = false,
  DateTime? createdAt,
  DateTime? updatedAt,
  int? goalId,
  int? sourceBillId,
}) => TransactionEntity(
  id: id,
  amount: amount,
  category: category,
  type: type,
  note: note,
  date: date ?? DateTime(2026, 9, 24, 12),
  isFixed: isFixed,
  isSynced: isSynced,
  createdAt: createdAt ?? DateTime(2026, 9, 24, 12),
  updatedAt: updatedAt ?? DateTime(2026, 9, 24, 13),
  goalId: goalId,
  sourceBillId: sourceBillId,
  sourceSplitId: sourceSplitId,
);

void main() {
  late AppDatabase db;
  late _SesudahAntre sesudahAntre;
  late TransactionLocalDataSourceImpl local;
  late _Remote remote;
  late _Net net;
  late _Auth auth;
  late int flush;
  late TransactionRepositoryImpl repo;
  final dicatat = <String>[];

  TransactionRepositoryImpl bangun(SessionGuard session) =>
      TransactionRepositoryImpl(
        localDataSource: local,
        remoteDataSource: remote,
        networkInfo: net,
        auth: auth,
        requestFlush: () async => flush++,
        session: session,
        recordError: (e, _) => dicatat.add('$e'),
      );

  setUpAll(() => registerFallbackValue(_FakeModel()));
  setUp(() {
    dicatat.clear();
    sesudahAntre = _SesudahAntre();
    db = AppDatabase(NativeDatabase.memory().interceptWith(sesudahAntre));
    local = TransactionLocalDataSourceImpl(db);
    remote = _Remote();
    net = _Net();
    auth = _Auth();
    final user = _User();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    when(() => net.isConnected).thenAnswer((_) async => true);
    when(() => remote.updateTransaction(any())).thenAnswer((_) async {});
    when(() => remote.deleteTransaction(any())).thenAnswer((_) async {});
    flush = 0;
    repo = bangun(SessionGuard(db: db, auth: auth));
  });
  tearDown(() => db.close());

  Future<List<SyncQueueData>> antrean() =>
      (db.select(db.syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  Future<void> sisip(TransactionEntity e) =>
      local.saveTransaction(TransactionModel.fromEntity(e));
  Future<Transaction?> baris(String id) => (db.select(
    db.transactions,
  )..where((t) => t.txId.equals(id))).getSingleOrNull();
  Future<void> splitAda(String id, {int payloadState = 0}) => db
      .into(db.splits)
      .insert(
        SplitsCompanion.insert(
          id: id,
          title: 'Warung',
          dayKey: 20260924,
          mode: 'equal',
          total: 90000,
          myShare: 30000,
          paidByMe: true,
          payload: '{}',
          payloadState: Value(payloadState),
          createdAt: DateTime(2026, 9, 24),
          updatedAt: DateTime(2026, 9, 24),
        ),
      );

  test(
    'T12.1 · update split_* dangling (online) → TANPA push langsung; lokal + antre update atomik; requestFlush',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      expect(
        await repo.updateTransaction(
          _tx(
            'split_s1',
            amount: 25000,
            category: 'transport',
            sourceSplitId: 's1',
          ),
        ),
        const Right<Failure, void>(null),
      );
      await pumpEventQueue();
      verifyNever(() => remote.updateTransaction(any()));
      final r = (await baris('split_s1'))!;
      expect(
        [r.category, r.amount, r.isSynced, r.sourceSplitId],
        ['transport', 25000, false, 's1'],
      );
      final q = (await antrean()).single;
      expect(
        (q.operation, q.collectionPath),
        (SyncOperation.update, 'users/u1/transactions/split_s1'),
      );
      expect((jsonDecode(q.data) as Map)['sourceSplitId'], 's1');
      expect(flush, 1);
    },
  );

  test(
    'T12.2 · delete split_* (online) → TANPA delete langsung; lokal + antre delete',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      expect(
        await repo.deleteTransaction('split_s1'),
        const Right<Failure, void>(null),
      );
      await pumpEventQueue();
      verifyNever(() => remote.deleteTransaction(any()));
      expect(await baris('split_s1'), isNull);
      final q = (await antrean()).single;
      expect(
        (q.operation, q.collectionPath),
        (SyncOperation.delete, 'users/u1/transactions/split_s1'),
      );
      expect(flush, 1);
    },
  );

  test(
    'T12.3 · regresi: transaksi BIASA tetap push langsung saat online, tanpa antrean',
    () async {
      await sisip(_tx('uuid-1'));
      await repo.updateTransaction(_tx('uuid-1', category: 'transport'));
      verify(() => remote.updateTransaction(any())).called(1);
      expect(await antrean(), isEmpty);
      expect(flush, 0);
    },
  );

  test(
    'T12.4 · regresi: hapus transaksi biasa tetap delete langsung',
    () async {
      await sisip(_tx('uuid-1'));
      await repo.deleteTransaction('uuid-1');
      verify(() => remote.deleteTransaction('uuid-1')).called(1);
      expect(await antrean(), isEmpty);
    },
  );

  test(
    'T12.5 · V4/C9: split_* tanpa login → NotSignedInFailure; baris, antrean, remote tak tersentuh',
    () async {
      when(() => auth.currentUser).thenReturn(null);
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      expect(
        await repo.updateTransaction(
          _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
        ),
        const Left<Failure, void>(NotSignedInFailure()),
      );
      expect((await baris('split_s1'))!.category, 'food');
      expect(await antrean(), isEmpty);
      verifyNever(() => remote.updateTransaction(any()));
      await pumpEventQueue();
      expect(flush, 0);
    },
  );

  test(
    'T12.6 · zombie (§6.4c a): create mengantre → hapus dari halaman Transaksi → flush → dokumen TIDAK ada',
    () async {
      final fs = FakeFirebaseFirestore();
      final m = TransactionModel.fromEntity(_tx('split_x', sourceSplitId: 'x'));
      await local.saveTransaction(m);
      await local.addToSyncQueue(
        itemId: m.id,
        collectionPath: 'users/u1/transactions/split_x',
        data: m.toFirestore(),
        operation: SyncOperation.create,
      );
      await repo.deleteTransaction('split_x');
      await SyncService(
        db: db,
        networkInfo: net,
        auth: auth,
        firestore: fs,
      ).requestFlush();
      expect(
        (await fs.doc('users/u1/transactions/split_x').get()).exists,
        isFalse,
      );
      verifyNever(() => remote.deleteTransaction(any()));
    },
  );

  test(
    'T12.7 · race nominal basi (§6.4c b): update ledger lalu edit kategori → cloud = keduanya, berurutan',
    () async {
      final fs = FakeFirebaseFirestore();
      final dariLedger = TransactionModel.fromEntity(
        _tx('split_y', amount: 40000, sourceSplitId: 'y'),
      );
      await local.saveTransaction(dariLedger);
      await local.addToSyncQueue(
        itemId: dariLedger.id,
        collectionPath: 'users/u1/transactions/split_y',
        data: dariLedger.toFirestore(),
        operation: SyncOperation.update,
      );
      await repo.updateTransaction(
        _tx(
          'split_y',
          amount: 40000,
          category: 'transport',
          sourceSplitId: 'y',
        ),
      );
      await SyncService(
        db: db,
        networkInfo: net,
        auth: auth,
        firestore: fs,
      ).requestFlush();
      final doc = (await fs.doc('users/u1/transactions/split_y').get()).data()!;
      expect(doc['amount'], 40000);
      expect(doc['category'], 'transport');
      expect((await baris('split_y'))!.isSynced, isTrue); // P1
    },
  );

  test(
    'T12.8 · V4/E9 di DATA LAYER: split tertaut terbuka → nominal/tanggal/tipe dari sheet DIABAIKAN',
    () async {
      await splitAda('s1');
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      await repo.updateTransaction(
        _tx(
          'split_s1',
          amount: 999,
          date: DateTime(2026, 9, 1, 8),
          type: TransactionType.income,
          category: 'transport',
          note: 'Makan bareng kantor',
          sourceSplitId: 's1',
        ),
      );
      final r = (await baris('split_s1'))!;
      expect(
        [r.amount, r.date, r.type],
        [30000, DateTime(2026, 9, 24, 12), 'expense'],
      );
      expect([r.category, r.note], ['transport', 'Makan bareng kantor']);
      expect(
        (jsonDecode((await antrean()).single.data) as Map)['amount'],
        30000,
      ); // payload = baris baca ulang
    },
  );

  test(
    'T12.9 · V4: baris sudah tak ada (sheet basi) → CacheFailure; baris TIDAK dihidupkan lagi; nol antrean',
    () async {
      expect(
        await repo.updateTransaction(
          _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
        ),
        const Left<Failure, void>(CacheFailure()),
      );
      await pumpEventQueue();
      expect(await baris('split_s1'), isNull);
      expect(await antrean(), isEmpty);
      expect(flush, 0);
    },
  );

  test(
    'T12.10 · V4/K4: sesi berganti sebelum commit → SessionChangedFailure; rollback total',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      final r = await bangun(_GuardBerganti(db: db, auth: auth))
          .updateTransaction(
            _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
          );
      expect(r, const Left<Failure, void>(SessionChangedFailure()));
      expect((await baris('split_s1'))!.category, 'food');
      expect(await antrean(), isEmpty);
      await pumpEventQueue();
      expect(flush, 0);
    },
  );

  test(
    'T12.11 · E11: split tertaut TAK BISA DIBUKA → nominal tetap bisa diperbaiki',
    () async {
      await splitAda('s1', payloadState: 1);
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      await repo.updateTransaction(
        _tx('split_s1', amount: 27000, sourceSplitId: 's1'),
      );
      expect((await baris('split_s1'))!.amount, 27000);
    },
  );

  // ── Di luar 11 test brief: bolong yang tak terkunci T12.1–T12.11 ───────────

  test(
    'T12.12 · E9 terkunci: goalId & kolom terlarang dari sheet basi DIABAIKAN; updatedAt tertulis; isSynced turun',
    () async {
      await splitAda('s1');
      await sisip(_tx('split_s1', sourceSplitId: 's1', isSynced: true));
      await local.markSynced('split_s1');
      final sebelum = (await baris('split_s1'))!;
      await repo.updateTransaction(
        _tx(
          'split_s1',
          category: 'transport',
          isSynced: true,
          goalId: 7,
          isFixed: true,
          sourceBillId: 99,
          createdAt: DateTime(2020),
          updatedAt: DateTime(2026, 9, 25, 9),
          sourceSplitId: 'lain',
        ),
      );
      final r = (await baris('split_s1'))!;
      expect(r.category, 'transport');
      expect(r.updatedAt, DateTime(2026, 9, 25, 9));
      expect(r.isSynced, isFalse);
      expect(
        [
          r.goalId,
          r.isFixed,
          r.sourceBillId,
          r.createdAt,
          r.sourceSplitId,
          r.syncedAt,
        ],
        [null, false, null, sebelum.createdAt, 's1', sebelum.syncedAt],
      );
    },
  );

  test(
    'T12.13 · dangling (E11): kolom sheet tertulis; createdAt/isFixed/sourceBillId/sourceSplitId/syncedAt TIDAK; payload = baris',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1', isSynced: true));
      await local.markSynced('split_s1');
      final sebelum = (await baris('split_s1'))!;
      expect(sebelum.syncedAt, isNotNull);
      await repo.updateTransaction(
        _tx(
          'split_s1',
          amount: 27000,
          category: 'transport',
          note: 'perbaikan',
          type: TransactionType.income,
          date: DateTime(2026, 9, 1, 8),
          goalId: 7,
          updatedAt: DateTime(2026, 9, 25, 9),
          isSynced: true,
          isFixed: true,
          sourceBillId: 99,
          createdAt: DateTime(2020),
          sourceSplitId: 'lain',
        ),
      );
      final r = (await baris('split_s1'))!;
      expect(
        [
          r.amount,
          r.category,
          r.note,
          r.type,
          r.date,
          r.goalId,
          r.updatedAt,
          r.isSynced,
        ],
        [
          27000,
          'transport',
          'perbaikan',
          'income',
          DateTime(2026, 9, 1, 8),
          7,
          DateTime(2026, 9, 25, 9),
          false,
        ],
      );
      expect(
        [r.createdAt, r.isFixed, r.sourceBillId, r.sourceSplitId, r.syncedAt],
        [sebelum.createdAt, false, null, 's1', sebelum.syncedAt],
      );
      final data = jsonDecode((await antrean()).single.data) as Map;
      expect(
        [
          data['amount'],
          data['isFixed'],
          data['createdAt'],
          data['sourceSplitId'],
        ],
        [27000, false, sebelum.createdAt.toIso8601String(), 's1'],
      );
    },
  );

  test(
    'T12.14 · penentu jalur = awalan txId: split_* TANPA sourceSplitId tetap antrean & tetap terkunci',
    () async {
      await splitAda('s1');
      await sisip(_tx('split_s1'));
      expect(
        await repo.updateTransaction(
          _tx('split_s1', amount: 999, category: 'transport'),
        ),
        const Right<Failure, void>(null),
      );
      verifyNever(() => remote.updateTransaction(any()));
      final r = (await baris('split_s1'))!;
      expect([r.amount, r.category], [30000, 'transport']);
      expect((await antrean()).single.operation, SyncOperation.update);
    },
  );

  test(
    'T12.15 · cermin: id biasa BER-sourceSplitId tetap jalur biasa (push langsung, tanpa antrean)',
    () async {
      await sisip(_tx('uuid-1', sourceSplitId: 's9'));
      await repo.updateTransaction(
        _tx('uuid-1', category: 'transport', sourceSplitId: 's9'),
      );
      verify(() => remote.updateTransaction(any())).called(1);
      expect(await antrean(), isEmpty);
    },
  );

  test(
    'T12.16 · E11 cermin: payload RUSAK (state 2) → nominal tetap bisa diperbaiki',
    () async {
      await splitAda('s1', payloadState: 2);
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      await repo.updateTransaction(
        _tx('split_s1', amount: 27000, sourceSplitId: 's1'),
      );
      expect((await baris('split_s1'))!.amount, 27000);
    },
  );

  test(
    'T12.17 · irisan E10+V4: baris dihapus tapi split MASIH terbuka → CacheFailure, tak dihidupkan',
    () async {
      await splitAda('s1');
      expect(
        await repo.updateTransaction(
          _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
        ),
        const Left<Failure, void>(CacheFailure()),
      );
      expect(await baris('split_s1'), isNull);
      expect(await antrean(), isEmpty);
    },
  );

  test(
    'T12.18 · irisan presedensi: tanpa login DAN baris hilang → NotSignedInFailure (login dicek lebih dulu)',
    () async {
      when(() => auth.currentUser).thenReturn(null);
      expect(
        await repo.updateTransaction(_tx('split_s1', sourceSplitId: 's1')),
        const Left<Failure, void>(NotSignedInFailure()),
      );
      expect(await baris('split_s1'), isNull);
    },
  );

  test(
    'T12.19 · V4/C9: hapus split_* tanpa login → NotSignedInFailure; baris, antrean, remote tak tersentuh',
    () async {
      when(() => auth.currentUser).thenReturn(null);
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      expect(
        await repo.deleteTransaction('split_s1'),
        const Left<Failure, void>(NotSignedInFailure()),
      );
      await pumpEventQueue();
      expect(await baris('split_s1'), isNotNull);
      expect(await antrean(), isEmpty);
      verifyNever(() => remote.deleteTransaction(any()));
      expect(flush, 0);
    },
  );

  test(
    'T12.20 · V4/K4: hapus split_*, sesi berganti → SessionChangedFailure; baris kembali, antrean kosong',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      final r = await bangun(
        _GuardBerganti(db: db, auth: auth),
      ).deleteTransaction('split_s1');
      expect(r, const Left<Failure, void>(SessionChangedFailure()));
      await pumpEventQueue();
      expect(await baris('split_s1'), isNotNull);
      expect(await antrean(), isEmpty);
      expect(flush, 0);
    },
  );

  test(
    'T12.21 · K4 urutan: epoch naik SESUDAH antre, sebelum commit → SessionChangedFailure; rollback termasuk isSynced',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1', isSynced: true));
      final sebelum = (await baris('split_s1'))!;
      sesudahAntre.aksi = () => db.sessionEpoch++;
      expect(
        await repo.updateTransaction(
          _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
        ),
        const Left<Failure, void>(SessionChangedFailure()),
      );
      await pumpEventQueue();
      expect(sesudahAntre.terpicu, isTrue);
      expect(await baris('split_s1'), sebelum);
      expect(await antrean(), isEmpty);
      expect(flush, 0);
    },
  );

  test(
    'T12.22 · K4 urutan (hapus): epoch naik SESUDAH antre, sebelum commit → SessionChangedFailure; rollback',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      final sebelum = (await baris('split_s1'))!;
      sesudahAntre.aksi = () => db.sessionEpoch++;
      expect(
        await repo.deleteTransaction('split_s1'),
        const Left<Failure, void>(SessionChangedFailure()),
      );
      await pumpEventQueue();
      expect(sesudahAntre.terpicu, isTrue);
      expect(await baris('split_s1'), sebelum);
      expect(await antrean(), isEmpty);
      expect(flush, 0);
    },
  );

  test(
    'M3 · §7.2: SqliteException memuat note (judul split) → yang dikirim ke Crashlytics TANPA isi',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      await db.customStatement(
        'CREATE TRIGGER gagal_tulis BEFORE UPDATE ON transactions '
        "BEGIN SELECT RAISE(ABORT, 'disk'); END",
      );
      final tx = _tx('split_s1', note: 'Warung Bu Tini', sourceSplitId: 's1');
      // Prasyarat: galat mentahnya memang membocorkan note.
      await expectLater(
        local.updateTransaction(TransactionModel.fromEntity(tx)),
        throwsA(
          predicate<Object>((e) => e.toString().contains('Warung Bu Tini')),
        ),
      );
      expect(
        await repo.updateTransaction(tx),
        const Left<Failure, void>(CacheFailure()),
      );
      expect(dicatat, hasLength(1));
      expect(dicatat.single, contains('SqliteException'));
      expect(dicatat.single, isNot(contains('Warung Bu Tini')));
    },
  );

  test(
    'M3 · transaksi biasa: galat push memuat note → tersaring juga',
    () async {
      await sisip(_tx('tx-1'));
      when(
        () => remote.updateTransaction(any()),
      ).thenThrow(const FormatException('note: Warung Bu Tini'));
      await repo.updateTransaction(_tx('tx-1', note: 'Warung Bu Tini'));
      expect(dicatat, hasLength(1));
      expect(dicatat.single, isNot(contains('Warung Bu Tini')));
    },
  );

  group(
    'flush fire-and-forget: data sudah ter-commit, kegagalan flush bukan kegagalan tulis',
    () {
      TransactionRepositoryImpl denganFlush(Future<void> Function() f) =>
          TransactionRepositoryImpl(
            localDataSource: local,
            remoteDataSource: remote,
            networkInfo: net,
            auth: auth,
            requestFlush: f,
            session: SessionGuard(db: db, auth: auth),
          );

      test(
        'T12.23 · flush gagal asinkron → tetap Right; tulisan tetap ada',
        () async {
          await sisip(_tx('split_s1', sourceSplitId: 's1'));
          final r = denganFlush(() async => throw StateError('flush'));
          expect(
            await r.updateTransaction(
              _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
            ),
            const Right<Failure, void>(null),
          );
          await pumpEventQueue();
          expect((await baris('split_s1'))!.category, 'transport');
        },
      );

      test(
        'T12.24 · flush LEMPAR SINKRON → tetap Right (update & hapus); tulisan tetap ada',
        () async {
          await sisip(_tx('split_s1', sourceSplitId: 's1'));
          final r = denganFlush(() => throw StateError('flush'));
          expect(
            await r.updateTransaction(
              _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
            ),
            const Right<Failure, void>(null),
          );
          expect((await baris('split_s1'))!.category, 'transport');
          expect(
            await r.deleteTransaction('split_s1'),
            const Right<Failure, void>(null),
          );
          expect(await baris('split_s1'), isNull);
        },
      );

      test(
        'T12.25 · flush tak kunjung selesai → pemanggil tak ikut menunggu',
        () async {
          await sisip(_tx('split_s1', sourceSplitId: 's1'));
          final r = denganFlush(() => Completer<void>().future);
          expect(
            await r
                .updateTransaction(
                  _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
                )
                .timeout(const Duration(seconds: 2)),
            const Right<Failure, void>(null),
          );
        },
      );
    },
  );

  test(
    'T12.26 · galat Drift non-sesi saat edit → CacheFailure (bukan Future gagal); rollback; nol flush',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      sesudahAntre.aksi = () => throw StateError('disk penuh');
      expect(
        await repo.updateTransaction(
          _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
        ),
        const Left<Failure, void>(CacheFailure()),
      );
      await pumpEventQueue();
      expect(sesudahAntre.terpicu, isTrue);
      expect((await baris('split_s1'))!.category, 'food');
      expect(await antrean(), isEmpty);
      expect(flush, 0);
    },
  );

  test(
    'T12.27 · galat Drift non-sesi saat hapus → CacheFailure (bukan Future gagal); rollback; nol flush',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      sesudahAntre.aksi = () => throw StateError('disk penuh');
      expect(
        await repo.deleteTransaction('split_s1'),
        const Left<Failure, void>(CacheFailure()),
      );
      await pumpEventQueue();
      expect(sesudahAntre.terpicu, isTrue);
      expect(await baris('split_s1'), isNotNull);
      expect(await antrean(), isEmpty);
      expect(flush, 0);
    },
  );

  test(
    'T12.34 · kontrak datasource: baris hilang → false (bukan lemparan), nol tulisan',
    () async {
      final m = TransactionModel.fromEntity(
        _tx('split_s1', sourceSplitId: 's1'),
      );
      expect(
        await local.updateSplitTxWithQueue(m, uid: 'u1', ensureSession: () {}),
        isFalse,
      );
      expect(await baris('split_s1'), isNull);
      expect(await antrean(), isEmpty);
    },
  );

  group('regresi transaksi BIASA: tak ada perilaku V4/K1 yang bocor', () {
    test(
      'T12.28 · baris biasa hilang → tetap upsert (cermin T12.9), semua kolom sheet tertulis',
      () async {
        expect(
          await repo.updateTransaction(
            _tx(
              'uuid-1',
              amount: 25000,
              createdAt: DateTime(2020),
              isFixed: true,
            ),
          ),
          const Right<Failure, void>(null),
        );
        final r = (await baris('uuid-1'))!;
        expect(
          [r.amount, r.createdAt, r.isFixed],
          [25000, DateTime(2020), true],
        );
        verify(() => remote.updateTransaction(any())).called(1);
        expect(await antrean(), isEmpty);
      },
    );

    test(
      'T12.29 · tanpa login → tetap tulis lokal + Right (cermin T12.5); tanpa antrean/remote/flush',
      () async {
        when(() => auth.currentUser).thenReturn(null);
        await sisip(_tx('uuid-1'));
        expect(
          await repo.updateTransaction(_tx('uuid-1', category: 'transport')),
          const Right<Failure, void>(null),
        );
        expect((await baris('uuid-1'))!.category, 'transport');
        expect(
          await repo.deleteTransaction('uuid-1'),
          const Right<Failure, void>(null),
        );
        expect(await baris('uuid-1'), isNull);
        await pumpEventQueue();
        expect(await antrean(), isEmpty);
        verifyNever(() => remote.updateTransaction(any()));
        verifyNever(() => remote.deleteTransaction(any()));
        expect(flush, 0);
      },
    );

    test(
      'T12.30 · offline → lokal + antre update/delete; tanpa flush',
      () async {
        when(() => net.isConnected).thenAnswer((_) async => false);
        await sisip(_tx('uuid-1'));
        await repo.updateTransaction(_tx('uuid-1', category: 'transport'));
        expect((await baris('uuid-1'))!.category, 'transport');
        await repo.deleteTransaction('uuid-1');
        await pumpEventQueue();
        expect(await baris('uuid-1'), isNull);
        expect((await antrean()).map((q) => (q.operation, q.collectionPath)), [
          (SyncOperation.update, 'users/u1/transactions/uuid-1'),
          (SyncOperation.delete, 'users/u1/transactions/uuid-1'),
        ]);
        verifyNever(() => remote.updateTransaction(any()));
        verifyNever(() => remote.deleteTransaction(any()));
        expect(flush, 0);
      },
    );

    test(
      'T12.31 · online + push gagal → fallback antrean tetap jalan; tanpa flush',
      () async {
        when(
          () => remote.updateTransaction(any()),
        ).thenThrow(Exception('jaringan'));
        when(
          () => remote.deleteTransaction(any()),
        ).thenThrow(Exception('jaringan'));
        await sisip(_tx('uuid-1'));
        expect(
          await repo.updateTransaction(_tx('uuid-1', category: 'transport')),
          const Right<Failure, void>(null),
        );
        expect(
          await repo.deleteTransaction('uuid-1'),
          const Right<Failure, void>(null),
        );
        await pumpEventQueue();
        expect((await antrean()).map((q) => q.operation), [
          SyncOperation.update,
          SyncOperation.delete,
        ]);
        expect(flush, 0);
      },
    );

    test('T12.32 · online + push sukses → markSynced tetap jalan', () async {
      await sisip(_tx('uuid-1'));
      await repo.updateTransaction(_tx('uuid-1', category: 'transport'));
      final r = (await baris('uuid-1'))!;
      expect(r.isSynced, isTrue);
      expect(r.syncedAt, isNotNull);
    });

    test(
      'T12.33 · penjaga sesi TAK dikonsultasi: guard yang selalu menolak tak mengubah hasil (cermin T12.10)',
      () async {
        final r = bangun(_GuardBerganti(db: db, auth: auth));
        await sisip(_tx('uuid-1'));
        expect(
          await r.updateTransaction(_tx('uuid-1', category: 'transport')),
          const Right<Failure, void>(null),
        );
        expect((await baris('uuid-1'))!.category, 'transport');
        expect(
          await r.deleteTransaction('uuid-1'),
          const Right<Failure, void>(null),
        );
        expect(await baris('uuid-1'), isNull);
        verify(() => remote.updateTransaction(any())).called(1);
        verify(() => remote.deleteTransaction('uuid-1')).called(1);
      },
    );
  });

  // ── R1 review: tak ada fixture di atas yang menaruh baris tetangga di samping
  // tulisan split, dan urutan K4 baru terkunci di cabang dangling. ───────────

  test(
    'T12.35 · lingkup update (I1): baris tetangga tak tersentuh di kedua cabang; satu item antrean per edit',
    () async {
      await splitAda('s1'); // split_s1 terbuka → terkunci; split_s2 dangling
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      await sisip(_tx('split_s2', sourceSplitId: 's2'));
      await sisip(_tx('uuid-1'));
      final s2Awal = await baris('split_s2');
      final biasaAwal = await baris('uuid-1');

      expect(
        await repo.updateTransaction(
          _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
        ),
        const Right<Failure, void>(null),
      );
      expect((await baris('split_s1'))!.category, 'transport');
      expect(await baris('split_s2'), s2Awal);
      expect(await baris('uuid-1'), biasaAwal);

      final s1Terkunci = await baris('split_s1');
      expect(
        await repo.updateTransaction(
          _tx('split_s2', amount: 27000, sourceSplitId: 's2'),
        ),
        const Right<Failure, void>(null),
      );
      expect((await baris('split_s2'))!.amount, 27000);
      expect(await baris('split_s1'), s1Terkunci);
      expect(await baris('uuid-1'), biasaAwal);

      expect((await antrean()).map((q) => (q.operation, q.itemId)), [
        (SyncOperation.update, 'split_s1'),
        (SyncOperation.update, 'split_s2'),
      ]);
    },
  );

  test(
    'T12.36 · lingkup hapus (I1): baris tetangga utuh; hanya path target yang diantre',
    () async {
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      await sisip(_tx('split_s2', sourceSplitId: 's2'));
      await sisip(_tx('uuid-1'));
      final s2Awal = await baris('split_s2');
      final biasaAwal = await baris('uuid-1');
      expect(
        await repo.deleteTransaction('split_s1'),
        const Right<Failure, void>(null),
      );
      expect(await baris('split_s1'), isNull);
      expect(await baris('split_s2'), s2Awal);
      expect(await baris('uuid-1'), biasaAwal);
      expect(
        (await antrean()).single.collectionPath,
        'users/u1/transactions/split_s1',
      );
    },
  );

  test(
    'T12.37 · lingkup baca splits (I1): split LAIN yang terbuka tak mengunci transaksi dangling',
    () async {
      await splitAda('lain');
      await sisip(_tx('split_s1', sourceSplitId: 's1'));
      expect(
        await repo.updateTransaction(
          _tx('split_s1', amount: 27000, sourceSplitId: 's1'),
        ),
        const Right<Failure, void>(null),
      );
      expect((await baris('split_s1'))!.amount, 27000);
    },
  );

  test(
    'T12.38 · irisan terkunci × K4 (I2): epoch naik SESUDAH antre, sebelum commit → SessionChangedFailure; rollback total',
    () async {
      await splitAda('s1');
      await sisip(_tx('split_s1', sourceSplitId: 's1', isSynced: true));
      final sebelum = (await baris('split_s1'))!;
      sesudahAntre.aksi = () => db.sessionEpoch++;
      expect(
        await repo.updateTransaction(
          _tx('split_s1', category: 'transport', sourceSplitId: 's1'),
        ),
        const Left<Failure, void>(SessionChangedFailure()),
      );
      await pumpEventQueue();
      expect(sesudahAntre.terpicu, isTrue);
      expect(await baris('split_s1'), sebelum);
      expect(await antrean(), isEmpty);
      expect(flush, 0);
    },
  );

  test(
    'T12.39 · hapus baris yang sudah hilang (M1/M2): Right, satu item delete ber-itemId txId, flush (idempoten)',
    () async {
      expect(
        await repo.deleteTransaction('split_s1'),
        const Right<Failure, void>(null),
      );
      await pumpEventQueue();
      final q = (await antrean()).single;
      expect(
        (q.operation, q.itemId, q.collectionPath),
        (SyncOperation.delete, 'split_s1', 'users/u1/transactions/split_s1'),
      );
      expect(flush, 1);
    },
  );
}
