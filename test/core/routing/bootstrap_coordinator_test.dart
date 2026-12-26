// test/core/routing/bootstrap_coordinator_test.dart
import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/routing/bootstrap_coordinator.dart';
import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/core/session/data_owner_guard.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sync_user_settings_usecase.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_scheduler.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_settings_datasource.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_settings_entity.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/challenge/domain/repositories/challenge_repository.dart';
import 'package:penyintas_app/features/goal/domain/repositories/goal_repository.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/streak/domain/repositories/streak_repository.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/category_repository.dart';

class _MockSyncUserSettings extends Mock implements SyncUserSettingsUseCase {}

class _MockAuthRepo extends Mock implements AuthRepository {}

class _MockBudgetRepo extends Mock implements BudgetRepository {}

class _MockGoalRepo extends Mock implements GoalRepository {}

class _MockOnbDs extends Mock implements OnboardingLocalDataSource {}

class _MockPrefsRepo extends Mock implements PreferencesRepository {}

class _MockBillRepo extends Mock implements BillRepository {}

class _MockBillReminderScheduler extends Mock
    implements BillReminderScheduler {}

class _MockBillReminderSettingsDs extends Mock
    implements BillReminderSettingsDatasource {}

class _MockStreakRepo extends Mock implements StreakRepository {}

class _MockChallengeRepo extends Mock implements ChallengeRepository {}

class _MockSplitRepo extends Mock implements SplitRepository {}

class _MockCategoryRepo extends Mock implements CategoryRepository {}

class _MockDataOwner extends Mock implements DataOwnerGuard {}

class _MockSession extends Mock implements SessionGuard {}

void main() {
  late _MockSyncUserSettings syncUserSettings;
  late _MockAuthRepo authRepo;
  late _MockBudgetRepo budgetRepo;
  late _MockGoalRepo goalRepo;
  late _MockOnbDs onbDs;
  late _MockPrefsRepo prefsRepo;
  late _MockBillRepo billRepo;
  late _MockBillReminderScheduler billScheduler;
  late _MockBillReminderSettingsDs billReminderSettingsDs;
  late _MockStreakRepo streakRepo;
  late _MockChallengeRepo challengeRepo;
  late _MockSplitRepo splitRepo;
  late _MockCategoryRepo categoryRepo;
  late _MockDataOwner dataOwner;
  late _MockSession session;
  late SessionToken? token;
  late OnboardingGate gate;
  late int onCompleteCalls;

  setUpAll(() {
    registerFallbackValue(const NoParams());
    registerFallbackValue(PreferencesEntity.defaults);
    registerFallbackValue(<BillEntity>[]);
    registerFallbackValue(const SessionToken('u', 0));
    registerFallbackValue(() => true);
  });
  setUp(() {
    syncUserSettings = _MockSyncUserSettings();
    authRepo = _MockAuthRepo();
    when(
      () => authRepo.ensureProfile(),
    ).thenAnswer((_) async => const Right(unit));
    budgetRepo = _MockBudgetRepo();
    goalRepo = _MockGoalRepo();
    onbDs = _MockOnbDs();
    prefsRepo = _MockPrefsRepo();
    billRepo = _MockBillRepo();
    billScheduler = _MockBillReminderScheduler();
    billReminderSettingsDs = _MockBillReminderSettingsDs();
    streakRepo = _MockStreakRepo();
    challengeRepo = _MockChallengeRepo();
    splitRepo = _MockSplitRepo();
    categoryRepo = _MockCategoryRepo();
    when(
      () => categoryRepo.syncCategoriesFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(
      () => budgetRepo.syncBudgetLimitsFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    dataOwner = _MockDataOwner();
    session = _MockSession();
    token = const SessionToken('u1', 0);
    when(() => session.capture()).thenAnswer((_) => token);
    when(
      () => session.isCurrent(any()),
    ).thenAnswer((i) => i.positionalArguments.first == token);
    // Default: data lokal BELUM lengkap (profil default) → ensure() menunggu.
    when(
      () => prefsRepo.read(),
    ).thenAnswer((_) async => PreferencesEntity.defaults);
    when(() => dataOwner.bindCurrentUser()).thenAnswer((_) async {});
    onCompleteCalls = 0;
    when(
      () => syncUserSettings(any()),
    ).thenAnswer((_) async => const Right(unit));
    when(
      () => budgetRepo.syncBudgetFromRemote(),
    ).thenAnswer((_) async => const Right(null));
    when(
      () => goalRepo.syncGoalsFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(() => onbDs.isOnboardingCompleted()).thenAnswer((_) async => true);
    when(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).thenAnswer((_) async => const Right(unit));
    when(
      () => billRepo.syncBillsFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(
      () => billRepo.watchActiveBills(),
    ).thenAnswer((_) => Stream.value(const Right(<BillEntity>[])));
    when(
      () => billReminderSettingsDs.read(),
    ).thenAnswer((_) async => (daysBefore: 1, hour: 9));
    when(
      () => billScheduler.rescheduleAll(
        any(),
        globalDaysBefore: any(named: 'globalDaysBefore'),
        globalHour: any(named: 'globalHour'),
        masihSah: any(named: 'masihSah'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => streakRepo.syncMarksFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(() => streakRepo.pushPendingMarks()).thenAnswer((_) async => 0);
    when(
      () => challengeRepo.syncChallengesFromRemote(),
    ).thenAnswer((_) async => const Right(null));
    when(
      () => challengeRepo.pushPendingChallenges(),
    ).thenAnswer((_) async => const Right(null));
    when(
      () => splitRepo.syncSplitsFromRemote(),
    ).thenAnswer((_) async => const Right(0));
    when(
      () => splitRepo.reevaluatePayloadStates(),
    ).thenAnswer((_) async => const Right(0));
  });

  /// Gate ASLI, bukan tiruan: urutan budget → profil dan jawaban terlambat
  /// ikut teruji bersama koordinator.
  BootstrapCoordinator build({
    Duration? stepTimeout,
    Duration? pullTimeout,
    Stream<bool>? connectivityChanges,
  }) {
    gate = OnboardingGate(
      budgetRepository: budgetRepo,
      onboardingDs: onbDs,
      prefsRepo: prefsRepo,
      session: session,
      pullTimeout: pullTimeout ?? const Duration(seconds: 15),
    );
    return BootstrapCoordinator(
      syncUserSettings: syncUserSettings,
      authRepository: authRepo,
      gate: gate,
      goalRepository: goalRepo,
      billRepository: billRepo,
      billReminderScheduler: billScheduler,
      billReminderSettings: billReminderSettingsDs,
      streakRepository: streakRepo,
      challengeRepository: challengeRepo,
      splitRepository: splitRepo,
      categoryRepository: categoryRepo,
      budgetRepository: budgetRepo,
      connectivityChanges: connectivityChanges,
      dataOwner: dataOwner,
      session: session,
      onComplete: () => onCompleteCalls++,
      stepTimeout: stepTimeout ?? const Duration(seconds: 3),
    );
  }

  void lokalLengkap() => when(() => prefsRepo.read()).thenAnswer(
    (_) async => PreferencesEntity.defaults.copyWith(profileCompleted: true),
  );

  void semuaTarikanMacet() {
    when(
      () => syncUserSettings(any()),
    ).thenAnswer((_) => Completer<Either<Failure, Unit>>().future);
    when(() => budgetRepo.syncBudgetFromRemote()).thenAnswer(
      (_) => Completer<Either<Failure, BudgetSettingsEntity?>>().future,
    );
    when(
      () => goalRepo.syncGoalsFromRemote(),
    ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
    when(
      () => billRepo.syncBillsFromRemote(),
    ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
    when(
      () => streakRepo.syncMarksFromRemote(),
    ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
    when(
      () => challengeRepo.syncChallengesFromRemote(),
    ).thenAnswer((_) => Completer<Either<Failure, void>>().future);
    when(
      () => splitRepo.syncSplitsFromRemote(),
    ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
    when(
      () => splitRepo.reevaluatePayloadStates(),
    ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
    when(
      () => categoryRepo.syncCategoriesFromRemote(),
    ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
    when(
      () => budgetRepo.syncBudgetLimitsFromRemote(),
    ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
  }

  void verifyPengingat(int n) => verify(
    () => billScheduler.rescheduleAll(
      any(),
      globalDaysBefore: any(named: 'globalDaysBefore'),
      globalHour: any(named: 'globalHour'),
      masihSah: any(named: 'masihSah'),
    ),
  ).called(n);

  void verifyTanpaPengingatDanDorongan() {
    verifyNever(
      () => billScheduler.rescheduleAll(
        any(),
        globalDaysBefore: any(named: 'globalDaysBefore'),
        globalHour: any(named: 'globalHour'),
        masihSah: any(named: 'masihSah'),
      ),
    );
    verifyNever(() => streakRepo.pushPendingMarks());
    verifyNever(() => challengeRepo.pushPendingChallenges());
  }

  test(
    'ensure() menjalankan keenam langkah sync + onComplete (reset cache guard) SEKALI',
    () async {
      final c = build();
      await c.ensure();
      await c.settled;
      verify(() => syncUserSettings(any())).called(1);
      verify(() => budgetRepo.syncBudgetFromRemote()).called(1);
      verify(() => goalRepo.syncGoalsFromRemote()).called(1);
      verify(() => billRepo.syncBillsFromRemote()).called(1);
      verify(() => streakRepo.syncMarksFromRemote()).called(1);
      verify(
        () => prefsRepo.syncOnLaunch(
          budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
        ),
      ).called(1);
      expect(onCompleteCalls, 1);
      expect(c.isDone, true);
    },
  );

  test('ensure() mendorong penanda belum sinkron (pushPendingMarks) sesudah '
      'langkah lain selesai', () async {
    final c = build();
    await c.ensure();
    await c.settled;
    verify(() => streakRepo.pushPendingMarks()).called(1);
  });

  test('non-fatal: streak sync/push gagal → langkah lain tetap jalan, ensure() '
      'selesai', () async {
    when(
      () => streakRepo.syncMarksFromRemote(),
    ).thenThrow(Exception('offline'));
    when(() => streakRepo.pushPendingMarks()).thenThrow(Exception('offline'));
    final c = build();
    await c.ensure();
    await c.settled; // tak melempar
    verify(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).called(1);
    expect(c.isDone, true);
  });

  test('(a) memanggil scheduler.rescheduleAll pengingat tagihan setelah sync '
      'bills (device baru/reinstall langsung dapat pengingat)', () async {
    final c = build();
    await c.ensure();
    await c.settled;
    verify(() => billRepo.syncBillsFromRemote()).called(1);
    verify(
      () => billScheduler.rescheduleAll(
        any(),
        globalDaysBefore: 1,
        globalHour: 9,
        masihSah: any(named: 'masihSah'),
      ),
    ).called(1);
  });

  test(
    'non-fatal: reschedule pengingat tagihan gagal → ensure() tetap selesai',
    () async {
      when(
        () => billScheduler.rescheduleAll(
          any(),
          globalDaysBefore: any(named: 'globalDaysBefore'),
          globalHour: any(named: 'globalHour'),
          masihSah: any(named: 'masihSah'),
        ),
      ).thenThrow(Exception('notif error'));
      final c = build();
      await c.ensure();
      await c.settled; // tak melempar
      expect(c.isDone, true);
      expect(onCompleteCalls, 1);
    },
  );

  test('memo: panggilan paralel & berurutan → kerja jalan SEKALI', () async {
    final c = build();
    await Future.wait([c.ensure(), c.ensure()]);
    await c.ensure();
    await c.settled;
    verify(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).called(1);
    expect(onCompleteCalls, 1); // onComplete tak berulang tiap ensure()
  });

  test('non-fatal: identity gagal → syncOnLaunch tetap jalan, ensure() '
      'selesai', () async {
    when(() => syncUserSettings(any())).thenThrow(Exception('offline'));
    final c = build();
    await c.ensure(); // tak melempar
    await c.settled;
    verify(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).called(1);
    expect(c.isDone, true);
  });

  // Harapan lama ("budget gagal → syncOnLaunch tetap jalan") sengaja dibalik:
  // menyimpulkan profil tanpa tahu budgetnya membuka form profil untuk akun
  // lama.
  test('non-fatal: budget gagal → profil TIDAK ditarik, ensure() tetap '
      'selesai', () async {
    when(
      () => budgetRepo.syncBudgetFromRemote(),
    ).thenThrow(Exception('offline'));
    final c = build();
    await c.ensure(); // tak melempar
    await c.settled;
    verifyNever(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    );
    expect(c.isDone, true);
  });

  test('reset(): user berikutnya bootstrap dari awal', () async {
    final c = build();
    await c.ensure();
    await c.settled;
    c.reset();
    expect(c.isDone, false);
    await c.ensure();
    await c.settled;
    // V1 — login berikutnya WAJIB mengikat pemilik lagi (bukan memo per proses).
    verify(() => dataOwner.bindCurrentUser()).called(2);
    verify(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).called(2);
    expect(onCompleteCalls, 2);
  });

  test(
    'non-fatal: goal restore gagal → langkah lain tetap jalan, ensure() selesai',
    () async {
      when(
        () => goalRepo.syncGoalsFromRemote(),
      ).thenThrow(Exception('offline'));
      final c = build();
      await c.ensure();
      await c.settled; // tak melempar
      verify(
        () => prefsRepo.syncOnLaunch(
          budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
        ),
      ).called(1);
      expect(c.isDone, true);
    },
  );

  test('tarikan tantangan ikut blok pull paralel', () async {
    final c = build();
    await c.ensure();
    await c.settled;
    verify(() => challengeRepo.syncChallengesFromRemote()).called(1);
  });

  test('U46 · tarikan tantangan yang MACET tidak membatalkan dorongan — '
      'dorongan SELESAI, bukan sekadar terpanggil', () async {
    // D-9 Fase 1: dorongan yang ditaruh di dalam `Future.wait` tarikan
    // ber-timeout memang tetap TERPANGGIL — yang hilang adalah kesempatannya
    // SELESAI, karena `Future.wait` sudah menyerah lebih dulu. Karena itu
    // asersinya bendera penyelesaian, bukan `verify(...).called(1)`; yang
    // terakhir tetap hijau di kode yang sudah disabotase.
    var dorongSelesai = false;
    when(() => challengeRepo.syncChallengesFromRemote()).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(seconds: 5)); // macet
      return const Right(null);
    });
    when(() => challengeRepo.pushPendingChallenges()).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      dorongSelesai = true;
      return const Right(null);
    });

    final c = build(stepTimeout: const Duration(milliseconds: 50));
    await c.ensure();
    await c.settled;

    expect(dorongSelesai, isTrue);
  });

  test(
    'T14.15 · ensure() menarik split & mengevaluasi ulang payloadState',
    () async {
      await build().ensure();
      verify(() => splitRepo.syncSplitsFromRemote()).called(1);
      verify(() => splitRepo.reevaluatePayloadStates()).called(1);
    },
  );

  test(
    'T14.16 · restore melewati _stepTimeout: ensure() selesai, restore lanjut di latar belakang',
    () async {
      final selesai = Completer<Either<Failure, int>>();
      var rampung = false;
      when(
        () => splitRepo.syncSplitsFromRemote(),
      ).thenAnswer((_) => selesai.future.whenComplete(() => rampung = true));
      // Batas waktu: "tambahan tunggu ≈ 0" (K5b). Tanpa ini, restore yang
      // memakai anggaran lebih panjang dari `_stepTimeout` tetap hijau.
      await build(
        stepTimeout: const Duration(milliseconds: 10),
      ).ensure().timeout(const Duration(seconds: 2));
      expect(rampung, isFalse);
      selesai.complete(const Right(3));
      await pumpEventQueue();
      expect(rampung, isTrue);
    },
  );

  test(
    'T14.53 · evaluasi ulang payloadState macet: ensure() tetap selesai',
    () async {
      when(
        () => splitRepo.reevaluatePayloadStates(),
      ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
      final c = build(stepTimeout: const Duration(milliseconds: 10));
      await c.ensure().timeout(const Duration(seconds: 2));
      await c.settled.timeout(const Duration(seconds: 2));
      expect(c.isDone, isTrue);
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );

  test('T14.54 · paralel: restore & evaluasi ulang mulai walau langkah lain '
      'di blok yang sama belum selesai', () async {
    final goal = Completer<Either<Failure, int>>();
    when(() => goalRepo.syncGoalsFromRemote()).thenAnswer((_) => goal.future);
    final f = build().ensure();
    await pumpEventQueue();
    verify(() => splitRepo.syncSplitsFromRemote()).called(1);
    verify(() => splitRepo.reevaluatePayloadStates()).called(1);
    goal.complete(const Right(0));
    await f;
  });

  test('T14.55 · non-fatal: restore Left maupun melempar → langkah lain tetap '
      'jalan, ensure() selesai', () async {
    when(
      () => splitRepo.syncSplitsFromRemote(),
    ).thenAnswer((_) async => const Left(ServerFailure()));
    final a = build();
    await a.ensure();
    await a.settled;
    expect(a.isDone, isTrue);

    when(
      () => splitRepo.syncSplitsFromRemote(),
    ).thenAnswer((_) async => throw StateError('gagal'));
    final b = build();
    await b.ensure();
    await b.settled;
    expect(b.isDone, isTrue);
    verify(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).called(2);
  });

  test('T14.56 · reset(): sesi berikut menarik split lagi', () async {
    final c = build();
    await c.ensure();
    await c.settled;
    c.reset();
    await c.ensure();
    await c.settled;
    verify(() => splitRepo.syncSplitsFromRemote()).called(2);
    verify(() => splitRepo.reevaluatePayloadStates()).called(2);
  });

  /// Semua langkah `_run` sesudah bind; masing-masing mencatat diri SEKETIKA
  /// saat dipanggil, sehingga langkah yang berjalan sebelum bind selesai
  /// pasti mendahului 'bind' di [urutan].
  const semuaLangkah = [
    'identity',
    'budget',
    'goal',
    'bills',
    'streak',
    'challenge',
    'split',
    'reevaluate',
    'prefs',
    'bills-aktif',
    'push-marks',
    'push-challenges',
  ];

  void catatSemuaLangkah(List<String> urutan) {
    when(() => syncUserSettings(any())).thenAnswer((_) async {
      urutan.add('identity');
      return const Right(unit);
    });
    when(() => budgetRepo.syncBudgetFromRemote()).thenAnswer((_) async {
      urutan.add('budget');
      return const Right(null);
    });
    when(() => goalRepo.syncGoalsFromRemote()).thenAnswer((_) async {
      urutan.add('goal');
      return const Right(0);
    });
    when(() => billRepo.syncBillsFromRemote()).thenAnswer((_) async {
      urutan.add('bills');
      return const Right(0);
    });
    when(() => streakRepo.syncMarksFromRemote()).thenAnswer((_) async {
      urutan.add('streak');
      return const Right(0);
    });
    when(() => challengeRepo.syncChallengesFromRemote()).thenAnswer((_) async {
      urutan.add('challenge');
      return const Right(null);
    });
    when(() => splitRepo.syncSplitsFromRemote()).thenAnswer((_) async {
      urutan.add('split');
      return const Right(0);
    });
    when(() => splitRepo.reevaluatePayloadStates()).thenAnswer((_) async {
      urutan.add('reevaluate');
      return const Right(0);
    });
    when(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).thenAnswer((_) async {
      urutan.add('prefs');
      return const Right(unit);
    });
    when(() => billRepo.watchActiveBills()).thenAnswer((_) {
      urutan.add('bills-aktif');
      return Stream.value(const Right(<BillEntity>[]));
    });
    when(() => streakRepo.pushPendingMarks()).thenAnswer((_) async {
      urutan.add('push-marks');
      return 0;
    });
    when(() => challengeRepo.pushPendingChallenges()).thenAnswer((_) async {
      urutan.add('push-challenges');
      return const Right(null);
    });
  }

  test('T14A.6 · V1: pemilik diikat SEBELUM restore apa pun', () async {
    final urutan = <String>[];
    // Bind SELESAI baru dicatat: mutan paralel yang menaruh bind di urutan
    // pertama `Future.wait` tetap kalah oleh restore yang mencatat seketika.
    when(() => dataOwner.bindCurrentUser()).thenAnswer((_) async {
      await Future<void>.delayed(Duration.zero);
      urutan.add('bind');
    });
    catatSemuaLangkah(urutan);
    final c = build();
    await c.ensure();
    await c.settled;
    expect(urutan.first, 'bind');
    expect(urutan, containsAll(semuaLangkah));
  });

  test(
    'T14A.7 · V1: bind gagal → restore TIDAK berjalan (gagal-tertutup)',
    () async {
      when(
        () => dataOwner.bindCurrentUser(),
      ).thenThrow(StateError('sapuan gagal'));
      final urutan = <String>[];
      catatSemuaLangkah(urutan);
      await expectLater(build().ensure(), throwsStateError);
      expect(
        urutan,
        isEmpty,
        reason: 'tak satu pun langkah restore boleh jalan',
      );
      verifyNever(() => syncUserSettings(any()));
      verifyNever(() => budgetRepo.syncBudgetFromRemote());
      verifyNever(() => goalRepo.syncGoalsFromRemote());
      verifyNever(() => billRepo.syncBillsFromRemote());
      verifyNever(() => streakRepo.syncMarksFromRemote());
      verifyNever(() => challengeRepo.syncChallengesFromRemote());
      verifyNever(() => splitRepo.syncSplitsFromRemote());
      verifyNever(() => splitRepo.reevaluatePayloadStates());
      verifyNever(
        () => prefsRepo.syncOnLaunch(
          budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
        ),
      );
      verifyNever(() => billRepo.watchActiveBills());
      verifyNever(() => streakRepo.pushPendingMarks());
      verifyNever(() => challengeRepo.pushPendingChallenges());
      expect(onCompleteCalls, 0);
    },
  );

  group('dua tahap', () {
    const cepat = Duration(milliseconds: 30);

    test(
      'data lokal lengkap: ensure() selesai walau SEMUA tarikan macet',
      () async {
        lokalLengkap();
        semuaTarikanMacet();
        final c = build();
        await c.ensure().timeout(const Duration(milliseconds: 200));
        expect(c.isDone, isFalse, reason: 'kesimpulan masih ditunda');
      },
    );

    test('data lokal belum lengkap: ensure() menunggu paling lama '
        'stepTimeout, tarikan lanjut', () async {
      final macet = Completer<Either<Failure, BudgetSettingsEntity?>>();
      when(
        () => budgetRepo.syncBudgetFromRemote(),
      ).thenAnswer((_) => macet.future);
      final c = build(stepTimeout: cepat);
      final jam = Stopwatch()..start();
      await c.ensure().timeout(const Duration(seconds: 2));
      expect(jam.elapsed, greaterThanOrEqualTo(cepat));
      expect(gate.budgetAnswered, isFalse);

      macet.complete(const Right(null));
      await c.settled;
      expect(gate.budgetAnswered, isTrue);
      expect(c.isDone, isTrue);
    });

    test(
      'semua tarikan macet: isDone tetap menjadi true sesudah batas tunggu',
      () async {
        lokalLengkap();
        semuaTarikanMacet();
        final c = build(stepTimeout: cepat, pullTimeout: cepat);
        await c.ensure();
        await c.settled.timeout(const Duration(seconds: 2));
        expect(c.isDone, isTrue);
        expect(onCompleteCalls, 1);
      },
    );

    test('dorongan streak/tantangan yang macet tidak menahan ensure() maupun '
        'isDone', () async {
      when(
        () => streakRepo.pushPendingMarks(),
      ).thenAnswer((_) => Completer<int>().future);
      when(
        () => challengeRepo.pushPendingChallenges(),
      ).thenAnswer((_) => Completer<Either<Failure, void>>().future);
      final c = build();
      await c.ensure().timeout(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(c.isDone, isTrue);
      expect(onCompleteCalls, 1);
    });

    test('reset() selagi latar berjalan → isDone tetap false, onComplete tak '
        'dipanggil', () async {
      lokalLengkap();
      final macet = Completer<Either<Failure, int>>();
      when(
        () => goalRepo.syncGoalsFromRemote(),
      ).thenAnswer((_) => macet.future);
      final c = build();
      await c.ensure();
      c.reset();
      macet.complete(const Right(0));
      await c.settled;
      expect(c.isDone, isFalse);
      expect(onCompleteCalls, 0);
      verifyTanpaPengingatDanDorongan();
    });

    test('reset() meneruskan ke gate', () async {
      final c = build();
      await c.ensure();
      await c.settled;
      expect(gate.profileAnswered, isTrue);
      c.reset();
      expect(gate.profileAnswered, isFalse);
    });

    test('sapuan selagi latar berjalan (sebelum signOut) → rescheduleAll & '
        'dorongan tak dipanggil', () async {
      lokalLengkap();
      final macet = Completer<Either<Failure, int>>();
      when(
        () => goalRepo.syncGoalsFromRemote(),
      ).thenAnswer((_) => macet.future);
      final c = build();
      await c.ensure();
      token = null; // clearAllLocalData: epoch naik + segel tertutup
      macet.complete(const Right(0));
      await c.settled;
      verifyTanpaPengingatDanDorongan();
      expect(c.isDone, isFalse);
    });

    test('sapuan di antara pengingat dan dorongan → dorongan tak '
        'dipanggil', () async {
      // Diperiksa DI LUAR tiruan: galat `expect` di dalamnya ditelan
      // penangkap non-fatal koordinator.
      final sah = <bool>[];
      when(
        () => billScheduler.rescheduleAll(
          any(),
          globalDaysBefore: any(named: 'globalDaysBefore'),
          globalHour: any(named: 'globalHour'),
          masihSah: any(named: 'masihSah'),
        ),
      ).thenAnswer((i) async {
        final masihSah = i.namedArguments[#masihSah] as bool Function();
        sah.add(masihSah());
        token = null;
        sah.add(masihSah());
      });
      final c = build();
      await c.ensure();
      await c.settled;
      expect(sah, [true, false], reason: 'penjadwal harus tahu sesinya habis');
      verifyNever(() => streakRepo.pushPendingMarks());
      verifyNever(() => challengeRepo.pushPendingChallenges());
    });
  });

  group('retry()', () {
    test(
      'menarik ulang di sesi yang sama, onComplete dipanggil lagi',
      () async {
        final jawaban = <Either<Failure, BudgetSettingsEntity?>>[
          const Left(ServerFailure()),
          const Right(null),
        ];
        when(
          () => budgetRepo.syncBudgetFromRemote(),
        ).thenAnswer((_) async => jawaban.removeAt(0));
        final c = build();
        await c.ensure();
        await c.settled;
        expect(gate.budgetAnswered, isFalse);

        await c.retry();
        expect(gate.profileAnswered, isTrue);
        expect(c.isDone, isTrue, reason: 'tidak pernah diturunkan');
        await c.settled;
        expect(onCompleteCalls, 2);
        verify(() => dataOwner.bindCurrentUser()).called(1);
        verify(() => goalRepo.syncGoalsFromRemote()).called(2);
      },
    );

    test('sesudah ensure() selesai tetapi latar pertama belum → isDone '
        'menjadi true; pengingat dan dorongan jalan tepat sekali', () async {
      lokalLengkap();
      final macet = Completer<Either<Failure, int>>();
      var n = 0;
      when(() => goalRepo.syncGoalsFromRemote()).thenAnswer(
        (_) => n++ == 0 ? macet.future : Future.value(const Right(0)),
      );
      final c = build();
      await c.ensure();
      expect(c.isDone, isFalse);
      await c.retry();
      await pumpEventQueue();
      expect(c.isDone, isTrue);
      macet.complete(const Right(0));
      await c.settled;
      expect(onCompleteCalls, 1);
      verifyPengingat(1);
      verify(() => streakRepo.pushPendingMarks()).called(1);
      verify(() => challengeRepo.pushPendingChallenges()).called(1);
    });

    test('selagi ensure() berjalan → ikut Future yang sama', () async {
      final macet = Completer<Either<Failure, int>>();
      when(
        () => goalRepo.syncGoalsFromRemote(),
      ).thenAnswer((_) => macet.future);
      final c = build();
      final e = c.ensure();
      final r = c.retry();
      expect(identical(e, r), isTrue);
      macet.complete(const Right(0));
      await r;
      await c.settled;
      verify(() => goalRepo.syncGoalsFromRemote()).called(1);
    });

    test('saat sesi tersegel → tak menarik, tak bind', () async {
      final c = build();
      await c.ensure();
      await c.settled;
      clearInteractions(goalRepo);
      clearInteractions(dataOwner);
      token = null;
      await c.retry();
      await c.settled;
      c.reset(); // logout: memo hilang, segel masih tertutup
      await c.retry();
      verifyNever(() => goalRepo.syncGoalsFromRemote());
      verifyNever(() => dataOwner.bindCurrentUser());
      expect(c.isDone, isFalse);
    });

    test('bind sempat gagal → retry() mengikat ulang sebelum menarik apa '
        'pun', () async {
      when(
        () => dataOwner.bindCurrentUser(),
      ).thenAnswer((_) async => throw StateError('sapuan gagal'));
      final c = build();
      await expectLater(c.ensure(), throwsStateError);
      await expectLater(c.retry(), throwsStateError);
      verifyNever(() => goalRepo.syncGoalsFromRemote());

      when(() => dataOwner.bindCurrentUser()).thenAnswer((_) async {});
      await c.retry();
      await c.settled;
      expect(c.isDone, isTrue);
    });
  });

  test('bootstrap memanggil ensureProfile sekali; kegagalannya tidak menahan '
      'yang lain', () async {
    when(() => authRepo.ensureProfile()).thenThrow(StateError('x'));
    final c = build();
    await c.ensure();
    await c.ensure();
    await c.settled;
    verify(() => authRepo.ensureProfile()).called(1);
    verify(() => goalRepo.syncGoalsFromRemote()).called(1);
    expect(c.isDone, isTrue);
  });

  group('pemulihan kategori dan limit', () {
    void kategoriMenjawab(List<Either<Failure, int>> jawaban) {
      var i = 0;
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenAnswer((_) async => jawaban[i++]);
    }

    VerificationResult tarikanKategori() =>
        verify(() => categoryRepo.syncCategoriesFromRemote());
    VerificationResult tarikanLimit() =>
        verify(() => budgetRepo.syncBudgetLimitsFromRemote());

    test('ensure memanggil kedua tarikan; galatnya tidak menahan '
        'bootstrap', () async {
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenThrow(StateError('x'));
      final c = build();
      await c.ensure();
      await c.settled;
      tarikanKategori().called(1);
      tarikanLimit().called(1);
      expect([c.isDone, onCompleteCalls], [true, 1]);
      c.onResumed(); // lemparan sinkron tidak membuatnya macet
      await pumpEventQueue();
      tarikanKategori().called(1);
    });

    test('yang gagal diulang saat koneksi kembali dan saat resume, yang '
        'berhasil tidak', () async {
      final koneksi = StreamController<bool>();
      addTearDown(koneksi.close);
      kategoriMenjawab(const [
        Left(NetworkFailure()),
        Left(ServerFailure()),
        Right(1),
      ]);
      final c = build(connectivityChanges: koneksi.stream);
      await c.ensure();
      await c.settled;
      koneksi.add(false); // putus, bukan kembali
      await pumpEventQueue();
      tarikanKategori().called(1);
      koneksi.add(true);
      await pumpEventQueue();
      tarikanKategori().called(1);
      c.onResumed();
      await pumpEventQueue();
      tarikanKategori().called(1);
      c.onResumed(); // sudah berhasil
      await pumpEventQueue();
      verifyNever(() => categoryRepo.syncCategoriesFromRemote());
      tarikanLimit().called(1);
      expect(onCompleteCalls, 1);
    });

    test('tarikan masih berjalan → resume tidak menggandakan', () async {
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenAnswer((_) => Completer<Either<Failure, int>>().future);
      final c = build(stepTimeout: const Duration(milliseconds: 10));
      await c.ensure();
      c.onResumed();
      await pumpEventQueue();
      tarikanKategori().called(1);
    });

    test('berhasil sesudah batas tunggu bootstrap → tidak diulang', () async {
      final jawaban = Completer<Either<Failure, int>>();
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenAnswer((_) => jawaban.future);
      final c = build(stepTimeout: const Duration(milliseconds: 10));
      await c.ensure();
      await c.settled;
      jawaban.complete(const Right(1));
      await pumpEventQueue();
      c.onResumed();
      await pumpEventQueue();
      tarikanKategori().called(1);
    });

    test('belum terikat atau sesi tersegel → resume tidak menarik', () async {
      final c = build()..onResumed(); // ensure() belum dipanggil
      await pumpEventQueue();
      verifyNever(() => categoryRepo.syncCategoriesFromRemote());
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenAnswer((_) async => const Left(NetworkFailure()));
      await c.ensure();
      await c.settled;
      token = null;
      c.onResumed();
      await pumpEventQueue();
      tarikanKategori().called(1);
    });

    test('hasil sesi lama tidak menandai sesi baru', () async {
      final lama = Completer<Either<Failure, int>>();
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenAnswer((_) => lama.future);
      final c = build(stepTimeout: const Duration(milliseconds: 10));
      await c.ensure();
      c.reset();
      token = const SessionToken('u2', 1);
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenAnswer((_) async => const Left(NetworkFailure()));
      await c.ensure();
      await c.settled;
      lama.complete(const Right(1));
      await pumpEventQueue();
      c.onResumed();
      await pumpEventQueue();
      tarikanKategori().called(3); // lama, baru, ulang
    });

    // Sapuan logout yang gagal menaikkan epoch, tetapi pengguna tetap login dan
    // reset() tidak dipanggil.
    test('epoch berganti tanpa reset() → tarikan berikutnya tidak '
        'macet', () async {
      final lama = Completer<Either<Failure, int>>();
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenAnswer((_) => lama.future);
      final c = build(stepTimeout: const Duration(milliseconds: 10));
      await c.ensure();
      await c.settled;
      token = const SessionToken('u1', 1);
      lama.complete(const Right(1));
      await pumpEventQueue();
      c.onResumed();
      await pumpEventQueue();
      tarikanKategori().called(2);
    });

    test('sesi baru menarik lagi walau sesi lama sudah berhasil', () async {
      final c = build();
      await c.ensure();
      await c.settled;
      c.reset();
      token = const SessionToken('u2', 1);
      await c.ensure();
      await c.settled;
      tarikanKategori().called(2);
      tarikanLimit().called(2);
    });

    test('retry() mengulang hanya yang belum berhasil', () async {
      kategoriMenjawab(const [Left(ServerFailure()), Right(1)]);
      final c = build();
      await c.ensure();
      await c.settled;
      await c.retry();
      await c.settled;
      tarikanKategori().called(2);
      tarikanLimit().called(1);
    });

    test('dispose → koneksi kembali tidak menarik lagi', () async {
      final koneksi = StreamController<bool>.broadcast();
      addTearDown(koneksi.close);
      when(
        () => categoryRepo.syncCategoriesFromRemote(),
      ).thenAnswer((_) async => const Left(NetworkFailure()));
      final c = build(connectivityChanges: koneksi.stream);
      await c.ensure();
      await c.settled;
      c.dispose();
      koneksi.add(true);
      await pumpEventQueue();
      tarikanKategori().called(1);
    });
  });
}
