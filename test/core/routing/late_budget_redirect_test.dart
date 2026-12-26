import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/category_repository.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/routing/app_router.dart';
import 'package:penyintas_app/core/routing/bootstrap_coordinator.dart';
import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/core/routing/onboarding_guard.dart';
import 'package:penyintas_app/core/session/data_owner_guard.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';
import 'package:penyintas_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sync_user_settings_usecase.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_scheduler.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_settings_datasource.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_local_datasource.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:penyintas_app/features/budget/data/models/budget_settings_model.dart';
import 'package:penyintas_app/features/budget/data/repositories/budget_repository_impl.dart';
import 'package:penyintas_app/features/challenge/domain/repositories/challenge_repository.dart';
import 'package:penyintas_app/features/goal/domain/repositories/goal_repository.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_local_datasource.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_remote_datasource.dart';
import 'package:penyintas_app/features/preferences/data/models/preferences_model.dart';
import 'package:penyintas_app/features/preferences/data/repositories/preferences_repository_impl.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/streak/domain/repositories/streak_repository.dart';

import '../../helpers/penentu_hapus_akun_tiruan.dart';

class _MockAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _MockOutbox extends Mock implements OutboxWriter {}

class _MockBudgetRemote extends Mock implements BudgetRemoteDatasource {}

class _MockPrefsRemote extends Mock implements PreferencesRemoteDatasource {}

class _MockSyncUserSettings extends Mock implements SyncUserSettingsUseCase {}

class _MockAuthRepo extends Mock implements AuthRepository {}

class _MockGoals extends Mock implements GoalRepository {}

class _MockBills extends Mock implements BillRepository {}

class _MockScheduler extends Mock implements BillReminderScheduler {}

class _MockReminderSettings extends Mock
    implements BillReminderSettingsDatasource {}

class _MockStreak extends Mock implements StreakRepository {}

class _MockChallenge extends Mock implements ChallengeRepository {}

class _MockNetwork extends Mock implements NetworkInfo {}

class _MockCategories extends Mock implements CategoryRepository {}

class _MockSplits extends Mock implements SplitRepository {}

/// #290 dari ujung ke ujung: Drift, repository, gate, guard, dan koordinator
/// SUNGGUHAN. Hanya jaringan yang ditiru.
void main() {
  final sl = GetIt.instance;
  late AppDatabase db;
  late _MockBudgetRemote budgetRemote;
  late OnboardingGate gate;
  late BootstrapCoordinator coordinator;

  setUpAll(() => registerFallbackValue(const NoParams()));

  Future<void> pasang({required Duration pullTimeout}) async {
    db = AppDatabase(NativeDatabase.memory());
    final auth = _MockAuth();
    final user = _MockUser();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    final session = SessionGuard(db: db, auth: auth);

    budgetRemote = _MockBudgetRemote();
    when(() => budgetRemote.getBudgetLimits(any())).thenAnswer((_) async => []);
    final network = _MockNetwork();
    when(() => network.isConnected).thenAnswer((_) async => true);
    final categories = _MockCategories();
    when(
      () => categories.syncCategoriesFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    final prefsRemote = _MockPrefsRemote();
    when(() => prefsRemote.fetch()).thenAnswer(
      (_) async => PreferencesModel.fromEntity(
        PreferencesEntity.defaults.copyWith(profileCompleted: true),
      ),
    );
    final budget = BudgetRepositoryImpl(
      local: BudgetLocalDatasourceImpl(db),
      remote: budgetRemote,
      outbox: _MockOutbox(),
      session: session,
      networkInfo: network,
      guards: PullGuards(
        db: db,
        sent: SentPaths(sessionEpoch: () => db.sessionEpoch),
      ),
    );
    final prefs = PreferencesRepositoryImpl(
      local: PreferencesLocalDatasourceImpl(db),
      remote: prefsRemote,
      session: session,
    );
    final onb = OnboardingLocalDataSourceImpl(db);
    gate = OnboardingGate(
      budgetRepository: budget,
      onboardingDs: onb,
      prefsRepo: prefs,
      session: session,
      pullTimeout: pullTimeout,
    );
    final guard = OnboardingGuard(
      onboardingDs: onb,
      prefsRepo: prefs,
      gate: gate,
    );

    final settings = _MockSyncUserSettings();
    final goals = _MockGoals();
    final bills = _MockBills();
    final streak = _MockStreak();
    final challenge = _MockChallenge();
    final splits = _MockSplits();
    when(() => settings(any())).thenAnswer((_) async => const Right(unit));
    when(
      () => goals.syncGoalsFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(
      () => bills.syncBillsFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(
      () => bills.watchActiveBills(),
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => streak.syncMarksFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(() => streak.pushPendingMarks()).thenAnswer((_) async => 0);
    when(
      () => challenge.syncChallengesFromRemote(),
    ).thenAnswer((_) async => const Right(null));
    when(
      () => challenge.pushPendingChallenges(),
    ).thenAnswer((_) async => const Right(null));
    when(
      () => splits.syncSplitsFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(
      () => splits.reevaluatePayloadStates(),
    ).thenAnswer((_) async => const Right(0));

    final authRepo = _MockAuthRepo();
    when(
      () => authRepo.ensureProfile(),
    ).thenAnswer((_) async => const Right(unit));
    coordinator = BootstrapCoordinator(
      syncUserSettings: settings,
      authRepository: authRepo,
      gate: gate,
      goalRepository: goals,
      billRepository: bills,
      billReminderScheduler: _MockScheduler(),
      billReminderSettings: _MockReminderSettings(),
      streakRepository: streak,
      challengeRepository: challenge,
      splitRepository: splits,
      categoryRepository: categories,
      budgetRepository: budget,
      dataOwner: DataOwnerGuard(
        db: db,
        auth: auth,
        onForeignDataCleared: () async {},
      ),
      session: session,
      onComplete: guard.resetCache,
      stepTimeout: const Duration(milliseconds: 20),
    );
    sl.registerSingleton<BootstrapCoordinator>(coordinator);
    sl.registerSingleton<OnboardingGuard>(guard);
    sl.registerSingleton<AccountDeletionResolver>(PenentuHapusAkunTiruan());
  }

  tearDown(() async {
    await coordinator.settled;
    await sl.reset();
    await db.close();
  });

  final model = BudgetSettingsModel(
    monthlyIncome: 3000000,
    paymentDate: 25,
    emergencyFundPct: 0.1,
    createdAt: DateTime(2026),
  );

  for (final (nama, batas) in [
    ('sebelum pullTimeout', const Duration(seconds: 15)),
    ('SESUDAH pullTimeout', const Duration(milliseconds: 40)),
  ]) {
    test('#290: budget cloud ada tapi tarikan lambat ($nama) → bukan '
        '/onboarding, lalu /dashboard begitu tiba', () async {
      await pasang(pullTimeout: batas);
      final jawaban = Completer<BudgetSettingsModel?>();
      when(
        () => budgetRemote.getBudgetSettings(),
      ).thenAnswer((_) => jawaban.future);

      expect(await redirectForAuthedUser('/dashboard'), '/data-belum-termuat');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(await redirectForAuthedUser('/data-belum-termuat'), isNull);

      final terjawab = Completer<void>();
      gate.addListener(() {
        if (gate.profileAnswered && !terjawab.isCompleted) terjawab.complete();
      });
      jawaban.complete(model);
      await terjawab.future.timeout(const Duration(seconds: 2));

      expect(await redirectForAuthedUser('/data-belum-termuat'), '/dashboard');
    });
  }

  test('server menjawab "tidak ada" → form budget terbuka', () async {
    await pasang(pullTimeout: const Duration(seconds: 15));
    when(() => budgetRemote.getBudgetSettings()).thenAnswer((_) async => null);
    expect(await redirectForAuthedUser('/dashboard'), '/onboarding');
  });

  test('tarikan gagal, lalu "Coba lagi" berhasil → /dashboard', () async {
    await pasang(pullTimeout: const Duration(seconds: 15));
    when(
      () => budgetRemote.getBudgetSettings(),
    ).thenAnswer((_) async => throw Exception('unavailable'));
    expect(await redirectForAuthedUser('/dashboard'), '/data-belum-termuat');

    when(() => budgetRemote.getBudgetSettings()).thenAnswer((_) async => model);
    await coordinator.retry();
    expect(await redirectForAuthedUser('/data-belum-termuat'), '/dashboard');
  });
}
