import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_local_datasource.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:penyintas_app/features/budget/data/models/budget_settings_model.dart';
import 'package:penyintas_app/features/budget/data/repositories/budget_repository_impl.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_cycle.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_limit_entity.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_settings_entity.dart';

import '../../../../helpers/penulis.dart';

class MockBudgetLocalDatasource extends Mock implements BudgetLocalDatasource {}

class MockBudgetRemoteDatasource extends Mock
    implements BudgetRemoteDatasource {}

class MockOutboxWriter extends Mock implements OutboxWriter {}

class MockNetworkInfo extends Mock implements NetworkInfo {}

class MockPullGuards extends Mock implements PullGuards {}

class MockSessionGuard extends Mock implements SessionGuard {}

class FakeBudgetSettingsEntity extends Fake implements BudgetSettingsEntity {}

void main() {
  setUpAll(() {
    registerFallbackValue(() {});
    registerFallbackValue(FakeBudgetSettingsEntity());
  });

  late BudgetRepositoryImpl repository;
  late MockBudgetLocalDatasource local;
  late MockBudgetRemoteDatasource remote;
  late MockSessionGuard session;

  final tEntity = BudgetSettingsEntity(
    monthlyIncome: 3000000,
    paymentDate: 25,
    otherFixedExpense: 800000,
    emergencyFundPct: 0.10,
    createdAt: DateTime(2026, 5, 8),
  );
  final tModel = BudgetSettingsModel(
    monthlyIncome: 3000000,
    paymentDate: 25,
    otherFixedExpense: 800000,
    emergencyFundPct: 0.10,
    createdAt: DateTime(2026, 5, 8),
  );

  setUp(() {
    local = MockBudgetLocalDatasource();
    remote = MockBudgetRemoteDatasource();
    session = MockSessionGuard();
    when(() => session.capture()).thenReturn(const SessionToken('uid-1', 0));
    repository = BudgetRepositoryImpl(
      local: local,
      remote: remote,
      outbox: MockOutboxWriter(),
      session: session,
      networkInfo: MockNetworkInfo(),
      guards: MockPullGuards(),
    );
  });

  group('syncBudgetFromRemote', () {
    test('local hit — returns local, tidak panggil remote', () async {
      when(() => local.getBudgetSettings()).thenAnswer((_) async => tEntity);

      final result = await repository.syncBudgetFromRemote();

      expect(result, Right<dynamic, BudgetSettingsEntity?>(tEntity));
      verifyNever(() => remote.getBudgetSettings());
    });

    test(
      'local miss + online + remote ada — cache lokal lalu return remote',
      () async {
        when(() => local.getBudgetSettings()).thenAnswer((_) async => null);
        when(() => remote.getBudgetSettings()).thenAnswer((_) async => tModel);
        when(
          () => local.seedBudgetSettings(
            any(),
            ensureCurrent: any(named: 'ensureCurrent'),
          ),
        ).thenAnswer((_) async => true);

        final result = await repository.syncBudgetFromRemote();

        expect(result, Right<dynamic, BudgetSettingsEntity?>(tModel));
        verify(
          () => local.seedBudgetSettings(
            tModel,
            ensureCurrent: any(named: 'ensureCurrent'),
          ),
        ).called(1);
        verifyNever(() => local.saveBudgetSettings(any()));
      },
    );

    void takMenulis() {
      verifyNever(() => local.saveBudgetSettings(any()));
      verifyNever(
        () => local.seedBudgetSettings(
          any(),
          ensureCurrent: any(named: 'ensureCurrent'),
        ),
      );
      verifyNever(
        () => local.seedBudgetDraft(
          any(),
          ensureCurrent: any(named: 'ensureCurrent'),
        ),
      );
    }

    // Pengganti "offline → Right(null)": offline berarti BELUM DIKETAHUI.
    test('local miss + server gagal → Left, tidak menulis', () async {
      when(() => local.getBudgetSettings()).thenAnswer((_) async => null);
      when(
        () => remote.getBudgetSettings(),
      ).thenThrow(const ServerException('unavailable'));

      final result = await repository.syncBudgetFromRemote();

      expect(result.fold((l) => l, (_) => null), isA<ServerFailure>());
      takMenulis();
    });

    test('local miss + dokumen tidak ada → Right(null)', () async {
      when(() => local.getBudgetSettings()).thenAnswer((_) async => null);
      when(() => remote.getBudgetSettings()).thenAnswer((_) async => null);

      final result = await repository.syncBudgetFromRemote();

      expect(result, const Right<Failure, BudgetSettingsEntity?>(null));
      takMenulis();
    });

    test('sesi tidak sah (capture null) → Left(SessionChangedFailure), remote '
        'tak dipanggil', () async {
      when(() => local.getBudgetSettings()).thenAnswer((_) async => null);
      when(() => session.capture()).thenReturn(null);

      final result = await repository.syncBudgetFromRemote();

      expect(result.fold((l) => l, (_) => null), isA<SessionChangedFailure>());
      verifyNever(() => remote.getBudgetSettings());
    });

    test('budget disimpan pengguna selagi tarikan → isian lokal yang '
        'dikembalikan', () async {
      final jawaban = <BudgetSettingsEntity?>[null, tEntity];
      when(
        () => local.getBudgetSettings(),
      ).thenAnswer((_) async => jawaban.removeAt(0));
      when(() => remote.getBudgetSettings()).thenAnswer(
        (_) async => BudgetSettingsModel(
          monthlyIncome: 1,
          paymentDate: 1,
          emergencyFundPct: 0.1,
          createdAt: DateTime(2026),
        ),
      );
      when(
        () => local.seedBudgetSettings(
          any(),
          ensureCurrent: any(named: 'ensureCurrent'),
        ),
      ).thenAnswer((_) async => false);

      expect(
        await repository.syncBudgetFromRemote(),
        Right<Failure, BudgetSettingsEntity?>(tEntity),
      );
    });
  });

  group('simpan lewat antrean', () {
    late AppDatabase db;
    late AuthTiruan auth;
    late BudgetRepositoryImpl repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      auth = authDengan('uid-1');
      repo = BudgetRepositoryImpl(
        local: BudgetLocalDatasourceImpl(db),
        remote: remote,
        outbox: penulis(db, auth, recordError: (_, _) {}),
        session: SessionGuard(db: db, auth: auth),
        networkInfo: MockNetworkInfo(),
        guards: MockPullGuards(),
      );
    });
    tearDown(() => db.close());

    Future<List<SyncQueueData>> antrean() => (db.select(
      db.syncQueue,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
    Map<String, dynamic> isi(SyncQueueData q) =>
        jsonDecode(q.data) as Map<String, dynamic>;

    final limit = BudgetLimitEntity(
      id: 0,
      category: 'makan',
      limitAmount: 500000,
      cycleType: BudgetCycle.monthly,
      isEnabled: true,
      updatedAt: DateTime(2026, 7, 1),
    );

    // #256: dulu menunggu `set()` sampai server menjawab.
    test('pengaturan → berhasil tanpa memanggil remote, satu item '
        'antrean', () async {
      expect(await repo.saveBudgetSettings(tEntity), const Right(null));
      final q = (await antrean()).single;
      expect(
        (q.operation, q.collectionPath),
        (SyncOperation.update, 'users/uid-1/budget_settings/current'),
      );
      expect(isi(q)['monthlyIncome'], 3000000);
      verifyZeroInteractions(remote);
    });

    test('pengaturan disimpan ulang → createdAt di antrean = yang pertama '
        'tersimpan', () async {
      await repo.saveBudgetSettings(tEntity);
      await repo.saveBudgetSettings(
        BudgetSettingsEntity(
          monthlyIncome: 4000000,
          paymentDate: 25,
          emergencyFundPct: 0.10,
          createdAt: DateTime(2030),
        ),
      );
      final q = (await antrean()).last;
      expect(isi(q)['monthlyIncome'], 4000000);
      expect(isi(q)['createdAt'], DateTime(2026, 5, 8).millisecondsSinceEpoch);
    });

    test('limit → item budget_limits/<kategori>, mengembalikan id', () async {
      final hasil = await repo.saveBudgetLimit(limit);
      final baris = await db.select(db.budgetLimits).getSingle();
      expect(hasil, Right<Failure, int>(baris.id));
      final q = (await antrean()).single;
      expect(
        (q.operation, q.collectionPath),
        (SyncOperation.update, 'users/uid-1/budget_limits/makan'),
      );
      expect(isi(q)['limitAmount'], 500000);
    });

    test('simpan lalu hapus limit → update, delete berurutan', () async {
      final id = (await repo.saveBudgetLimit(limit)).getOrElse(() => -1);
      expect(await repo.deleteBudgetLimit(id, 'makan'), const Right(null));
      expect(await db.select(db.budgetLimits).get(), isEmpty);
      expect((await antrean()).map((q) => (q.operation, q.collectionPath)), [
        (SyncOperation.update, 'users/uid-1/budget_limits/makan'),
        (SyncOperation.delete, 'users/uid-1/budget_limits/makan'),
      ]);
    });

    test('tanpa login → Left, tidak ada baris', () async {
      when(() => auth.currentUser).thenReturn(null);
      expect(
        (await repo.saveBudgetSettings(tEntity)).fold((l) => l, (_) => null),
        isA<NotSignedInFailure>(),
      );
      expect((await repo.saveBudgetLimit(limit)).isLeft(), isTrue);
      expect(await db.select(db.appSettings).get(), isEmpty);
      expect(await db.select(db.budgetLimits).get(), isEmpty);
      expect(await antrean(), isEmpty);
    });

    test('antrean gagal ditulis → barisnya batal, galat tanpa isi '
        'mentah', () async {
      await db.customStatement('DROP TABLE sync_queue');
      expect(
        await repo.saveBudgetSettings(tEntity),
        const Left<Failure, void>(UnknownFailure()),
      );
      expect((await repo.saveBudgetLimit(limit)).isLeft(), isTrue);
      expect(await db.select(db.appSettings).get(), isEmpty);
      expect(await db.select(db.budgetLimits).get(), isEmpty);
    });
  });
}
