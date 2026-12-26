import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/challenge/data/challenge_unsent_source.dart';
import 'package:penyintas_app/features/challenge/domain/entities/challenge_status.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_local_datasource.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_remote_datasource.dart';
import 'package:penyintas_app/features/preferences/data/profile_unsent_source.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/streak/data/streak_unsent_source.dart';
import 'package:penyintas_app/features/transaction/data/transaction_unsent_source.dart';

import '../../helpers/penulis.dart';

class _Network extends Mock implements NetworkInfo {}

class _Profil extends Mock implements PreferencesRemoteDatasource {}

class _Sync extends Mock implements SyncService {}

class _Sumber implements UnsentSource {
  _Sumber({this.siap, this.ada, this.sendsDirectly = false});
  final Future<void> Function()? siap;
  final Future<bool> Function()? ada;
  @override
  final bool sendsDirectly;
  int disiapkan = 0;
  @override
  Future<void> prepare() {
    disiapkan++;
    return siap?.call() ?? Future.value();
  }

  @override
  Future<bool> hasUnsent() => ada?.call() ?? Future.value(false);
}

void main() {
  setUpAll(() => registerFallbackValue(PreferencesEntity.defaults));

  final waktu = DateTime.utc(2026, 12, 21, 3);

  group('sumber tiap fitur', () {
    late AppDatabase db;
    late FakeFirebaseFirestore cloud;
    late _Network network;
    late _Profil profil;
    late PreferencesLocalDatasourceImpl prefs;
    late UnsentChanges perubahan;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      cloud = FakeFirebaseFirestore();
      network = _Network();
      profil = _Profil();
      prefs = PreferencesLocalDatasourceImpl(db);
      final auth = authDengan('u1');
      when(() => network.isConnected).thenAnswer((_) async => true);
      when(() => profil.mirror(any())).thenAnswer((_) async {});
      final outbox = penulis(db, auth);
      final sync = SyncService(
        db: db,
        networkInfo: network,
        auth: auth,
        firestore: cloud,
        recordError: (_, _) {},
      );
      addTearDown(sync.dispose);
      perubahan = UnsentChanges(
        sync: sync,
        sources: [
          transactionUnsentSource(db, outbox),
          streakUnsentSource(db, outbox),
          challengeUnsentSource(db, outbox),
          ProfileUnsentSource(
            local: prefs,
            remote: profil,
            session: SessionGuard(db: db, auth: auth),
          ),
        ],
      );
    });
    tearDown(() => db.close());

    void offline() =>
        when(() => network.isConnected).thenAnswer((_) async => false);
    Future<List<String>> antrean() async => [
      for (final q in await db.select(db.syncQueue).get())
        '${q.operation.name} ${q.collectionPath}',
    ];
    Future<void> transaksi(String id) => db
        .into(db.transactions)
        .insert(
          TransactionsCompanion.insert(
            txId: id,
            amount: 12000,
            category: 'food',
            type: 'expense',
            date: waktu,
            createdAt: waktu,
            updatedAt: waktu,
          ),
        );
    Future<void> tanda(int hari, {bool koreksi = false}) => db
        .into(db.streakDayMarks)
        .insert(
          StreakDayMarksCompanion.insert(
            dayKey: Value(hari),
            markedAt: waktu,
            timezone: 'WIB',
            viaClockCorrection: Value(koreksi),
          ),
        );
    Future<void> tantangan(int minggu) => db
        .into(db.weeklyChallenges)
        .insert(
          WeeklyChallengesCompanion.insert(
            weekKey: Value(minggu),
            category: const Value('food'),
            targetAmount: const Value(100),
            baselineAmount: const Value(120),
            status: ChallengeStatus.active,
            timezone: 'WIB',
            createdAt: waktu,
            updatedAt: waktu,
          ),
        );

    test('tidak ada apa-apa → hasAny false', () async {
      await perubahan.trySend();
      expect(await perubahan.hasAny(), isFalse);
      verifyNever(() => profil.mirror(any()));
    });

    test('transaksi isSynced false tanpa antrean → diantrekan sekali, tidak '
        'dobel bila dipanggil dua kali', () async {
      offline();
      await transaksi('t1');
      expect(await perubahan.hasAny(), isTrue);
      await perubahan.trySend();
      await perubahan.trySend();
      expect(await antrean(), ['create users/u1/transactions/t1']);
    });

    test('streak dan tantangan yatim → diantrekan', () async {
      offline();
      await tanda(20261221);
      await tantangan(20261221);
      await perubahan.trySend();
      expect(await antrean(), [
        'create users/u1/streak_marks/20261221',
        'create users/u1/challenges/20261221',
      ]);
      expect(await perubahan.hasAny(), isTrue);
    });

    test('streak viaClockCorrection → tidak diantrekan, tidak '
        'dihitung', () async {
      offline(); // saat online antreannya kosong lagi walau terkirim
      await tanda(20261221, koreksi: true);
      await perubahan.trySend();
      expect(await antrean(), isEmpty);
      expect(await perubahan.hasAny(), isFalse);
    });

    // Tanpa ini setiap logout yang bersih memberi peringatan palsu.
    test('semua terkirim lewat antrean → hasAny false', () async {
      await transaksi('t1');
      await tanda(20261221);
      await tantangan(20261221);
      await perubahan.trySend();
      expect(await perubahan.hasAny(), isFalse);
      for (final path in [
        'transactions/t1',
        'streak_marks/20261221',
        'challenges/20261221',
      ]) {
        expect((await cloud.doc('users/u1/$path').get()).exists, isTrue);
      }
    });

    test('profil bawaan (profileCompleted false) → tidak dihitung', () async {
      await prefs.write(PreferencesEntity.defaults);
      await perubahan.trySend();
      expect(await perubahan.hasAny(), isFalse);
      verifyNever(() => profil.mirror(any()));
    });

    group('profil selesai belum terkirim', () {
      setUp(
        () => prefs.write(
          PreferencesEntity.defaults.copyWith(profileCompleted: true),
        ),
      );

      test('dicoba sekali; berhasil → tidak dihitung', () async {
        expect(await perubahan.hasAny(), isTrue);
        await perubahan.trySend();
        verify(() => profil.mirror(any())).called(1);
        expect(await perubahan.hasAny(), isFalse);
      });

      test('gagal → tetap dihitung', () async {
        when(() => profil.mirror(any())).thenThrow(StateError('offline'));
        await perubahan.trySend();
        expect(await perubahan.hasAny(), isTrue);
      });

      test('terkirim sesudah pengguna keluar → baris akun berikutnya tidak '
          'ditandai', () async {
        final jawab = Completer<void>();
        when(() => profil.mirror(any())).thenAnswer((_) => jawab.future);
        final kirim = perubahan.trySend();
        await pumpEventQueue();
        await db.clearAllLocalData();
        jawab.complete();
        await kirim;
        expect(await prefs.hasPendingMirror(), isTrue);
      });
    });
  });

  group('UnsentChanges', () {
    late _Sync sync;
    setUp(() {
      sync = _Sync();
      when(() => sync.requestFlush(manual: true)).thenAnswer((_) async {});
      when(() => sync.hasPendingItems()).thenAnswer((_) async => false);
    });

    test('satu sumber melempar → sumber lain tetap disiapkan, hasAny '
        'true', () async {
      final rusak = _Sumber(
        siap: () => throw StateError('x'),
        ada: () => throw StateError('x'),
      );
      final sehat = _Sumber();
      final p = UnsentChanges(sync: sync, sources: [rusak, sehat]);
      await p.trySend();
      expect(sehat.disiapkan, 1);
      verify(() => sync.requestFlush(manual: true)).called(1);
      expect(await p.hasAny(), isTrue);
    });

    test('profil macet → requestFlush(manual: true) tetap '
        'dipanggil', () async {
      final macet = Completer<void>();
      final p = UnsentChanges(
        sync: sync,
        sources: [_Sumber(siap: () => macet.future, sendsDirectly: true)],
      );
      var selesai = false;
      unawaited(p.trySend().then((_) => selesai = true));
      await pumpEventQueue();
      verify(() => sync.requestFlush(manual: true)).called(1);
      expect(selesai, isFalse, reason: 'hasil profil tetap ditunggu');
      macet.complete();
      await pumpEventQueue();
      expect(selesai, isTrue);
    });

    test('kiriman menunggu sumber yang mengantrekan', () async {
      final antre = Completer<void>();
      final p = UnsentChanges(
        sync: sync,
        sources: [_Sumber(siap: () => antre.future)],
      );
      final kirim = p.trySend();
      await pumpEventQueue();
      verifyNever(() => sync.requestFlush(manual: true));
      antre.complete();
      await kirim;
      verify(() => sync.requestFlush(manual: true)).called(1);
    });

    test('antrean berisi, sumber kosong → hasAny true', () async {
      when(() => sync.hasPendingItems()).thenAnswer((_) async => true);
      expect(
        await UnsentChanges(sync: sync, sources: [_Sumber()]).hasAny(),
        isTrue,
      );
    });
  });
}
