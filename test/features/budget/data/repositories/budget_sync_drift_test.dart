import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';
import 'package:penyintas_app/core/sync/sync_dispatcher.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_local_datasource.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:penyintas_app/features/budget/data/models/budget_settings_model.dart';
import 'package:penyintas_app/features/budget/data/repositories/budget_repository_impl.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';

import '../../../../helpers/penulis.dart';

class _Network extends Mock implements NetworkInfo {}

/// Drift + model + Firestore tiruan sungguhan. #283 dulu lolos justru karena
/// datasource-nya di-mock: `jsonEncode` tidak pernah dijalankan.
void main() {
  late AppDatabase db;
  late FakeFirebaseFirestore firestore;
  late AuthTiruan auth;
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

  BudgetRepositoryImpl repo() => BudgetRepositoryImpl(
    local: local,
    remote: BudgetRemoteDatasourceImpl(auth: auth, firestore: firestore),
    outbox: penulis(db, auth),
    session: SessionGuard(db: db, auth: auth),
    networkInfo: network,
    guards: PullGuards(
      db: db,
      sent: SentPaths(sessionEpoch: () => db.sessionEpoch),
    ),
  );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    firestore = FakeFirebaseFirestore();
    local = BudgetLocalDatasourceImpl(db);
    auth = authDengan('u1');
    network = _Network();
    when(() => network.isConnected).thenAnswer((_) async => true);
  });
  tearDown(() => db.close());

  group('syncBudgetFromRemote', () {
    test('isConnected false tetapi server menjawab → jawaban dipakai', () async {
      // `isConnected` yang salah dulu dilaporkan sebagai "tidak ada budget" → form onboarding terbuka.
      when(() => network.isConnected).thenAnswer((_) async => false);
      await dok().set(budget().toFirestore());

      final hasil = await repo().syncBudgetFromRemote();

      expect(hasil.fold((_) => null, (b) => b)?.monthlyIncome, 3000000);
      expect((await local.getBudgetSettings())?.monthlyIncome, 3000000);
    });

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

  test('#283: item antrean pengaturan bisa dikirim dan dibaca balik', () async {
    expect((await repo().saveBudgetSettings(budget())).isRight(), isTrue);
    final item = await db.select(db.syncQueue).getSingle();
    await SyncDispatcher.dispatch(item, firestore);
    expect(BudgetSettingsModel.fromFirestore(await dok().get()), budget());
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

    test('dua simpan beruntun → dua item terkirim berurutan, cloud = simpanan '
        'terakhir', () async {
      when(() => network.isConnected).thenAnswer((_) async => false);
      await repo().saveBudgetSettings(budget(income: 5000000));
      await repo().saveBudgetSettings(budget(income: 6000000));
      expect(await db.select(db.syncQueue).get(), hasLength(2));

      when(() => network.isConnected).thenAnswer((_) async => true);
      await sync.requestFlush();
      expect((await dok().get()).data()!['monthlyIncome'], 6000000);
      expect(await db.select(db.syncQueue).get(), isEmpty);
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
