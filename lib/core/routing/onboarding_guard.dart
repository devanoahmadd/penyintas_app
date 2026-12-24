import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/core/routing/onboarding_status.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';

class OnboardingGuard {
  OnboardingGuard({
    required OnboardingLocalDataSource onboardingDs,
    required PreferencesRepository prefsRepo,
    required OnboardingGate gate,
  }) : _onboardingDs = onboardingDs,
       _prefsRepo = prefsRepo,
       _gate = gate;

  final OnboardingLocalDataSource _onboardingDs;
  final PreferencesRepository _prefsRepo;
  final OnboardingGate _gate;
  OnboardingStatus? _cache;

  Future<OnboardingStatus> status() async {
    final cache = _cache;
    if (cache != null) return cache;
    final hasil = await _hitung();
    // Hanya `done` yang tidak bisa berubah sendiri dalam satu sesi. Yang lain
    // berubah begitu jawaban server tiba.
    if (hasil == OnboardingStatus.done) _cache = hasil;
    return hasil;
  }

  Future<OnboardingStatus> _hitung() async {
    try {
      final prefs = await _prefsRepo.read();
      if (!prefs.profileCompleted) {
        // Budget ikut disyaratkan: tanpa jawabannya, akun lama yang sudah
        // punya budget tidak bisa dibedakan dari akun baru (§9).
        return _gate.profileAnswered && _gate.budgetAnswered
            ? OnboardingStatus.needsProfile
            : OnboardingStatus.unknown;
      }
      if (await _onboardingDs.isOnboardingCompleted()) {
        return OnboardingStatus.done;
      }
      return _gate.budgetAnswered
          ? OnboardingStatus.needsBudget
          : OnboardingStatus.unknown;
    } catch (_) {
      return OnboardingStatus.unknown;
    }
  }

  void resetCache() => _cache = null;
}
