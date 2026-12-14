// test/core/routing/bootstrap_coordinator_test.dart
import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/routing/bootstrap_coordinator.dart';
import 'package:penyintas_app/core/session/data_owner_guard.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sync_user_settings_usecase.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_scheduler.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_settings_datasource.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/challenge/domain/repositories/challenge_repository.dart';
import 'package:penyintas_app/features/goal/domain/repositories/goal_repository.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/streak/domain/repositories/streak_repository.dart';

class _MockSyncUserSettings extends Mock implements SyncUserSettingsUseCase {}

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

class _MockDataOwner extends Mock implements DataOwnerGuard {}

void main() {
  late _MockSyncUserSettings syncUserSettings;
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
  late _MockDataOwner dataOwner;
  late int onCompleteCalls;

  setUpAll(() {
    registerFallbackValue(const NoParams());
    registerFallbackValue(PreferencesEntity.defaults);
    registerFallbackValue(<BillEntity>[]);
  });
  setUp(() {
    syncUserSettings = _MockSyncUserSettings();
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
    dataOwner = _MockDataOwner();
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

  BootstrapCoordinator build({Duration? stepTimeout}) => BootstrapCoordinator(
    syncUserSettings: syncUserSettings,
    budgetRepository: budgetRepo,
    goalRepository: goalRepo,
    onboardingDs: onbDs,
    prefsRepo: prefsRepo,
    billRepository: billRepo,
    billReminderScheduler: billScheduler,
    billReminderSettings: billReminderSettingsDs,
    streakRepository: streakRepo,
    challengeRepository: challengeRepo,
    splitRepository: splitRepo,
    dataOwner: dataOwner,
    onComplete: () => onCompleteCalls++,
    stepTimeout: stepTimeout ?? const Duration(seconds: 3),
  );

  test(
    'ensure() menjalankan keenam langkah sync + onComplete (reset cache guard) SEKALI',
    () async {
      final c = build();
      await c.ensure();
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
    verify(() => streakRepo.pushPendingMarks()).called(1);
  });

  test('non-fatal: streak sync/push gagal → langkah lain tetap jalan, ensure() '
      'selesai', () async {
    when(
      () => streakRepo.syncMarksFromRemote(),
    ).thenThrow(Exception('offline'));
    when(() => streakRepo.pushPendingMarks()).thenThrow(Exception('offline'));
    final c = build();
    await c.ensure(); // tak melempar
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
    verify(() => billRepo.syncBillsFromRemote()).called(1);
    verify(
      () => billScheduler.rescheduleAll(
        any(),
        globalDaysBefore: 1,
        globalHour: 9,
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
        ),
      ).thenThrow(Exception('notif error'));
      final c = build();
      await c.ensure(); // tak melempar
      expect(c.isDone, true);
      expect(onCompleteCalls, 1);
    },
  );

  test('memo: panggilan paralel & berurutan → kerja jalan SEKALI', () async {
    final c = build();
    await Future.wait([c.ensure(), c.ensure()]);
    await c.ensure();
    verify(
      () => prefsRepo.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).called(1);
    expect(onCompleteCalls, 1); // onComplete tak berulang tiap ensure()
  });

  test(
    'non-fatal: identity/budget gagal → syncOnLaunch tetap jalan, ensure() selesai',
    () async {
      when(() => syncUserSettings(any())).thenThrow(Exception('offline'));
      when(
        () => budgetRepo.syncBudgetFromRemote(),
      ).thenThrow(Exception('offline'));
      final c = build();
      await c.ensure(); // tak melempar
      verify(
        () => prefsRepo.syncOnLaunch(
          budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
        ),
      ).called(1);
      expect(c.isDone, true);
    },
  );

  test('reset(): user berikutnya bootstrap dari awal', () async {
    final c = build();
    await c.ensure();
    c.reset();
    expect(c.isDone, false);
    await c.ensure();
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
      await c.ensure(); // tak melempar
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
    expect(a.isDone, isTrue);

    when(
      () => splitRepo.syncSplitsFromRemote(),
    ).thenAnswer((_) async => throw StateError('gagal'));
    final b = build();
    await b.ensure();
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
    c.reset();
    await c.ensure();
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
    await build().ensure();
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
}
