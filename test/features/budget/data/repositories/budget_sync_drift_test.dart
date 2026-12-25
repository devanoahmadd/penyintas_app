import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/sync_dispatcher.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_local_datasource.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:penyintas_app/features/budget/data/models/budget_settings_model.dart';
import 'package:penyintas_app/features/budget/data/repositories/budget_repository_impl.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Network extends Mock implements NetworkInfo {}

/// Remote sungguhan yang simpannya tidak pernah dijawab server.
class _RemoteMacet extends BudgetRemoteDatasourceImpl {
  _RemoteMacet({required super.auth, required super.firestore});

  @override
  Future<void> saveBudgetSettings(BudgetSettingsModel settings) =>
      Completer<void>().future;
}

/// Drift + model + Firestore tiruan sungguhan. #283 dulu lolos justru karena
/// datasource-nya di-mock: `jsonEncode` tidak pernah dijalankan.
void main() {
  late AppDatabase db;
  late FakeFirebaseFirestore firestore;
  late _Auth auth;
  late _Network network;
  late BudgetLocalDatasourceImpl local;

  BudgetSettingsModel budget({int income = 3000000}) => BudgetSettingsModel(
    monthlyIncome: income,
    paymentDate: 25,
    emergencyFundPct: 0.15,
    createdAt: DateTime(2026, 5, 8, 10, 30),
    rentExpense: 700000,
    otherFixedExpense: 100000,
  );

  DocumentReference<Map<String, dynamic>> dok() =>
      firestore.doc('users/u1/budget_settings/current');

  BudgetRepositoryImpl repo({
    BudgetRemoteDatasource? remote,
    Duration saveTimeout = const Duration(seconds: 5),
  }) => BudgetRepositoryImpl(
    local: local,
    remote:
        remote ?? BudgetRemoteDatasourceImpl(auth: auth, firestore: firestore),
    networkInfo: network,
    auth: auth,
    session: SessionGuard(db: db, auth: auth),
    saveTimeout: saveTimeout,
  );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    firestore = FakeFirebaseFirestore();
    local = BudgetLocalDatasourceImpl(db);
    auth = _Auth();
    network = _Network();
    final user = _User();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    when(() => network.isConnected).thenAnswer((_) async => true);
  });
  tearDown(() => db.close());

  group('syncBudgetFromRemote', () {
    test(
      'isConnected false tetapi server menjawab → jawaban dipakai',
      () async {
        // `isConnected` bergantung pada dns.google; jaringan yang memblokirnya
        // dulu dilaporkan sebagai "tidak ada budget" → form onboarding terbuka.
        when(() => network.isConnected).thenAnswer((_) async => false);
        await dok().set(budget().toFirestore());

        final hasil = await repo().syncBudgetFromRemote();

        expect(hasil.fold((_) => null, (b) => b)?.monthlyIncome, 3000000);
        expect((await local.getBudgetSettings())?.monthlyIncome, 3000000);
      },
    );

    test('dokumen tidak ada → Right(null)', () async {
      final hasil = await repo().syncBudgetFromRemote();
      expect(hasil.fold((l) => l, (b) => b), isNull);
      expect(hasil.isRight(), isTrue);
    });

    for (final income in [0, -5, null]) {
      test('dokumen income $income → draft terisi pengeluaran dan tanggal, '
          'Right(null)', () async {
        final data = budget().toFirestore();
        if (income == null) {
          data.remove('monthlyIncome');
        } else {
          data['monthlyIncome'] = income;
        }
        await dok().set(data);

        final hasil = await repo().syncBudgetFromRemote();

        expect(hasil.isRight(), isTrue);
        expect(hasil.fold((l) => l, (b) => b), isNull);
        final ds = OnboardingLocalDataSourceImpl(db);
        final draft = await ds.loadPartialOnboarding();
        expect(draft!.step, 0);
        expect(draft.income, 0);
        expect(draft.payday, 25);
        expect(draft.pct, 15);
        expect(draft.expenses['kos'], 700000);
        expect(await ds.isOnboardingCompleted(), isFalse);
      });
    }

    test('dokumen income bertipe teks → Left, tidak menulis', () async {
      await dok().set({...budget().toFirestore(), 'monthlyIncome': 'tiga'});

      final hasil = await repo().syncBudgetFromRemote();

      expect(hasil.isLeft(), isTrue);
      expect(await db.select(db.appSettings).get(), isEmpty);
    });

    test('sesi tersegel → Left(SessionChangedFailure)', () async {
      await dok().set(budget().toFirestore());
      await db.clearAllLocalData();

      final hasil = await repo().syncBudgetFromRemote();

      expect(hasil.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
      expect(await db.select(db.appSettings).get(), isEmpty);
    });
  });

  group('saveBudgetSettings', () {
    test('simpan online macet → Right sesudah batas waktu, lokal tersimpan, '
        'SyncQueue kosong', () async {
      final hasil = await repo(
        remote: _RemoteMacet(auth: auth, firestore: firestore),
        saveTimeout: const Duration(milliseconds: 20),
      ).saveBudgetSettings(budget()).timeout(const Duration(seconds: 2));

      expect(hasil.isRight(), isTrue);
      expect((await local.getBudgetSettings())?.monthlyIncome, 3000000);
      // Tulisannya masih dipegang antrean bawaan Firestore; mengantrekannya
      // juga di SyncQueue berarti dua penulis untuk satu dokumen.
      expect(await db.select(db.syncQueue).get(), isEmpty);
    });

    test('#283: simpan offline → item antrean bisa dikirim dan dibaca '
        'balik', () async {
      when(() => network.isConnected).thenAnswer((_) async => false);

      final hasil = await repo().saveBudgetSettings(budget());

      expect(hasil.isRight(), isTrue);
      final item = await db.select(db.syncQueue).getSingle();
      await SyncDispatcher.dispatch(item, firestore);
      final balik = BudgetSettingsModel.fromFirestore(await dok().get());
      expect(balik, budget());
    });
  });

  // Item antrean yang tertinggal akan terkirim BELAKANGAN dan mengembalikan
  // cloud ke isian lama.
  group('antrean lama tidak menimpa simpanan yang lebih baru', () {
    late SyncService sync;

    setUp(() {
      sync = SyncService(
        db: db,
        networkInfo: network,
        auth: auth,
        firestore: firestore,
        recordError: (_, _) {},
      );
    });

    void koneksi({required bool ada}) =>
        when(() => network.isConnected).thenAnswer((_) async => ada);

    test(
      'offline 5 juta → online 6 juta → flush: cloud tetap 6 juta',
      () async {
        koneksi(ada: false);
        await repo().saveBudgetSettings(budget(income: 5000000));
        koneksi(ada: true);
        await repo().saveBudgetSettings(budget(income: 6000000));
        await sync.requestFlush();
        expect((await dok().get()).data()!['monthlyIncome'], 6000000);
      },
    );

    test('simpan online macet → antrean lama tetap dibuang', () async {
      koneksi(ada: false);
      await repo().saveBudgetSettings(budget(income: 5000000));
      koneksi(ada: true);
      await repo(
        remote: _RemoteMacet(auth: auth, firestore: firestore),
        saveTimeout: const Duration(milliseconds: 20),
      ).saveBudgetSettings(budget(income: 6000000));
      expect(await db.select(db.syncQueue).get(), isEmpty);
    });

    test('dua kali simpan offline → hanya isian terakhir di antrean; dokumen '
        'lain tidak tersentuh', () async {
      koneksi(ada: false);
      await local.addToSyncQueue(
        itemId: 'lain',
        collectionPath: 'users/u1/goals/g1',
        data: const {'title': 'x'},
        operation: SyncOperation.update,
      );
      await repo().saveBudgetSettings(budget(income: 5000000));
      await repo().saveBudgetSettings(budget(income: 6000000));
      final isi = await db.select(db.syncQueue).get();
      expect(isi.map((e) => e.itemId), ['lain', 'budget_settings_current']);
      expect(isi.last.data, contains('6000000'));
    });
  });

  test('createdAt dibaca dari Timestamp maupun epoch', () async {
    final waktu = DateTime(2026, 5, 8, 10, 30);
    for (final nilai in [
      Timestamp.fromDate(waktu),
      waktu.millisecondsSinceEpoch,
    ]) {
      await dok().set({...budget().toFirestore(), 'createdAt': nilai});
      final m = BudgetSettingsModel.fromFirestore(await dok().get());
      expect(m.createdAt, waktu);
    }
  });

  group('seedBudgetSettings', () {
    test(
      'tidak menimpa budget yang disimpan selagi tarikan berjalan',
      () async {
        await local.saveBudgetSettings(budget(income: 5000000));
        expect(
          await local.seedBudgetSettings(budget(), ensureCurrent: () {}),
          isFalse,
        );
        expect((await local.getBudgetSettings())!.monthlyIncome, 5000000);
      },
    );

    test('sesi berganti → rollback, tidak ada baris', () async {
      await expectLater(
        local.seedBudgetSettings(
          budget(),
          ensureCurrent: () => throw const SessionChangedException(),
        ),
        throwsA(isA<SessionChangedException>()),
      );
      expect(await local.getBudgetSettings(), isNull);
    });
  });

  group('seedBudgetDraft', () {
    test('tidak menimpa draft maupun budget yang sudah ada', () async {
      final onboarding = OnboardingLocalDataSourceImpl(db);
      await onboarding.savePartialOnboarding(
        step: 1,
        income: 4000000,
        expenses: const {'kos': 1},
        pct: 10,
        payday: 1,
      );
      expect(
        await local.seedBudgetDraft(budget(income: 0), ensureCurrent: () {}),
        isFalse,
      );
      expect((await onboarding.loadPartialOnboarding())!.income, 4000000);

      await onboarding.clearPartialOnboarding();
      await local.saveBudgetSettings(budget(income: 5000000));
      expect(
        await local.seedBudgetDraft(budget(income: 0), ensureCurrent: () {}),
        isFalse,
      );
      expect((await local.getBudgetSettings())!.monthlyIncome, 5000000);
    });

    test('sesi berganti → rollback', () async {
      await expectLater(
        local.seedBudgetDraft(
          budget(income: 0),
          ensureCurrent: () => throw const SessionChangedException(),
        ),
        throwsA(isA<SessionChangedException>()),
      );
      expect(await db.select(db.appSettings).get(), isEmpty);
    });
  });
}
