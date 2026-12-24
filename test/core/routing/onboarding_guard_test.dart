// test/core/routing/onboarding_guard_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/core/routing/onboarding_guard.dart';
import 'package:penyintas_app/core/routing/onboarding_status.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';

class _MockOnbDs extends Mock implements OnboardingLocalDataSource {}

class _MockPrefsRepo extends Mock implements PreferencesRepository {}

class _MockGate extends Mock implements OnboardingGate {}

void main() {
  late _MockOnbDs onbDs;
  late _MockPrefsRepo prefsRepo;
  late _MockGate gate;
  late OnboardingGuard guard;

  setUp(() {
    onbDs = _MockOnbDs();
    prefsRepo = _MockPrefsRepo();
    gate = _MockGate();
    guard = OnboardingGuard(
      onboardingDs: onbDs,
      prefsRepo: prefsRepo,
      gate: gate,
    );
  });

  void lokal({required bool profil, required bool budget}) {
    when(() => prefsRepo.read()).thenAnswer(
      (_) async =>
          PreferencesEntity.defaults.copyWith(profileCompleted: profil),
    );
    when(() => onbDs.isOnboardingCompleted()).thenAnswer((_) async => budget);
  }

  void dijawab({required bool profil, required bool budget}) {
    when(() => gate.profileAnswered).thenReturn(profil);
    when(() => gate.budgetAnswered).thenReturn(budget);
  }

  // Form onboarding hanya boleh terbuka sesudah server MENJAWAB bahwa datanya
  // tidak ada. Selain itu `unknown`.
  const tabel = [
    (true, true, false, false, OnboardingStatus.done),
    (false, false, true, true, OnboardingStatus.needsProfile),
    (false, true, true, true, OnboardingStatus.needsProfile),
    (false, false, true, false, OnboardingStatus.unknown),
    (false, false, false, true, OnboardingStatus.unknown),
    (false, true, false, false, OnboardingStatus.unknown),
    (true, false, false, true, OnboardingStatus.needsBudget),
    (true, false, true, true, OnboardingStatus.needsBudget),
    (true, false, false, false, OnboardingStatus.unknown),
    (true, false, true, false, OnboardingStatus.unknown),
  ];
  for (final (profil, budget, jProfil, jBudget, harapan) in tabel) {
    test('lokal profil=$profil budget=$budget, dijawab profil=$jProfil '
        'budget=$jBudget → ${harapan.name}', () async {
      lokal(profil: profil, budget: budget);
      dijawab(profil: jProfil, budget: jBudget);
      expect(await guard.status(), harapan);
    });
  }

  // Pengganti A8 (dulu needsProfile): galat baca bukan bukti akun baru.
  test('galat baca lokal → unknown', () async {
    dijawab(profil: true, budget: true);
    when(() => prefsRepo.read()).thenThrow(Exception('boom'));
    expect(await guard.status(), OnboardingStatus.unknown);
  });

  test('hanya done yang di-cache: unknown lalu gate dijawab → needsBudget '
      'tanpa resetCache', () async {
    lokal(profil: true, budget: false);
    dijawab(profil: false, budget: false);
    expect(await guard.status(), OnboardingStatus.unknown);
    dijawab(profil: true, budget: true);
    expect(await guard.status(), OnboardingStatus.needsBudget);
    lokal(profil: true, budget: true);
    expect(await guard.status(), OnboardingStatus.done);
  });

  test('cache done: panggilan kedua tak query ulang', () async {
    lokal(profil: true, budget: true);
    await guard.status();
    await guard.status();
    verify(() => prefsRepo.read()).called(1);
  });

  test('resetCache → query ulang', () async {
    lokal(profil: true, budget: true);
    await guard.status();
    guard.resetCache();
    await guard.status();
    verify(() => prefsRepo.read()).called(2);
  });
}
