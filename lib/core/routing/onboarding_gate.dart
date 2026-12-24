import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';

/// Satu putaran tarikan budget → profil.
class _Rangkaian {
  _Rangkaian(this.token);

  final SessionToken token;
  late final Future<void> tunggu;

  /// Batas tunggunya sudah habis; `pull()` berikutnya memulai putaran baru.
  bool tua = false;
}

/// Dua tarikan yang menentukan "akun ini sudah pernah onboarding atau belum",
/// beserta catatan apakah server SUDAH MENJAWAB. Tanpa catatan itu, "belum
/// tahu" terbaca sebagai "belum onboarding" dan form kosong menimpa data cloud
/// (#319).
///
/// Batas waktu membatasi TUNGGU, bukan hasil: jawaban yang terlambat tetap
/// dicatat selama sesinya sama.
class OnboardingGate extends ChangeNotifier {
  OnboardingGate({
    required BudgetRepository budgetRepository,
    required OnboardingLocalDataSource onboardingDs,
    required PreferencesRepository prefsRepo,
    required SessionGuard session,
    Duration pullTimeout = const Duration(seconds: 15),
  }) : _budget = budgetRepository,
       _onboardingDs = onboardingDs,
       _prefs = prefsRepo,
       _session = session,
       _pullTimeout = pullTimeout;

  final BudgetRepository _budget;
  final OnboardingLocalDataSource _onboardingDs;
  final PreferencesRepository _prefs;
  final SessionGuard _session;
  final Duration _pullTimeout;

  bool _budgetAnswered = false;
  bool _profileAnswered = false;
  bool get budgetAnswered => _budgetAnswered;

  /// Hanya bisa `true` bila budget sudah terjawab saat profil ditarik.
  bool get profileAnswered => _profileAnswered;

  _Rangkaian? _berjalan;

  /// Naik di [reset]; rangkaian dari masa lama diabaikan.
  int _masa = 0;

  /// Data di perangkat sudah cukup untuk membuka Beranda. Galat → `false`.
  Future<bool> isLocalComplete() async {
    try {
      final prefs = await _prefs.read();
      return prefs.profileCompleted &&
          await _onboardingDs.isOnboardingCompleted();
    } catch (e, s) {
      _recordNonFatal(e, s);
      return false;
    }
  }

  /// Tidak pernah melempar dan selesai paling lama `pullTimeout`. Menumpang
  /// rangkaian yang masih berjalan, kecuali rangkaian itu sudah tua atau milik
  /// sesi lain.
  Future<void> pull() {
    final token = _session.capture();
    if (token == null) return Future.value();
    final ada = _berjalan;
    if (ada != null && !ada.tua && ada.token == token) return ada.tunggu;

    final r = _Rangkaian(token);
    _berjalan = r;
    return r.tunggu = _jalankan(
      r,
      _masa,
    ).timeout(_pullTimeout, onTimeout: () => r.tua = true);
  }

  Future<void> _jalankan(_Rangkaian r, int masa) async {
    // Sapuan logout menaikkan epoch lebih awal daripada [reset]. Tanpa cek
    // token, "profil kosong" yang tiba di antara keduanya membuka form profil
    // sekejap.
    bool sah() => masa == _masa && _session.isCurrent(r.token);
    try {
      final budget = await _budget.syncBudgetFromRemote();
      if (!sah()) return;
      if (budget.isLeft()) return _gagal(r);
      if (!_budgetAnswered) {
        _budgetAnswered = true;
        notifyListeners();
      }

      // Dibaca SESUDAH budget: tarikannya bisa baru saja menandai selesai, dan
      // nilai ini yang menentukan smart-default akun lama.
      final budgetSelesai = await _onboardingDs.isOnboardingCompleted();
      if (!sah()) return;
      final profil = await _prefs.syncOnLaunch(
        budgetOnboardingCompleted: budgetSelesai,
      );
      if (!sah()) return;
      if (profil.isLeft()) return _gagal(r);
      if (!_profileAnswered) {
        _profileAnswered = true;
        notifyListeners();
      }
    } catch (e, s) {
      _recordNonFatal(e, s);
      if (sah()) _gagal(r);
    } finally {
      if (identical(_berjalan, r)) _berjalan = null;
    }
  }

  /// Kegagalan rangkaian yang sudah digantikan bukan kabar.
  void _gagal(_Rangkaian r) {
    if (!identical(_berjalan, r)) return;
    // Dilepas SEBELUM memberi tahu: pendengar yang langsung memanggil [pull]
    // tidak boleh menumpang rangkaian yang sudah gagal.
    _berjalan = null;
    notifyListeners();
  }

  /// Dipanggil saat logout, lewat `BootstrapCoordinator.reset()`.
  void reset() {
    _masa++;
    _berjalan = null;
    _budgetAnswered = false;
    _profileAnswered = false;
  }

  static void _recordNonFatal(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
    } catch (_) {}
  }
}
