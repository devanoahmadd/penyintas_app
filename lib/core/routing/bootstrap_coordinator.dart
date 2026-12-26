import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/core/session/data_owner_guard.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sync_user_settings_usecase.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_scheduler.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_settings_datasource.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/challenge/domain/repositories/challenge_repository.dart';
import 'package:penyintas_app/features/goal/domain/repositories/goal_repository.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/streak/domain/repositories/streak_repository.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/category_repository.dart';

/// Bootstrap satu kali per sesi login, dipakai bersama splash (cold-start) dan
/// `_redirect` (fresh-login/deep-link).
///
/// Dua tahap:
/// 1. [ensure] — ikat pemilik data, lalu mulai semua tarikan. Data lokal sudah
///    lengkap → langsung selesai, jadi app terbuka tanpa menunggu jaringan.
///    Belum → menunggu paling lama `stepTimeout`.
/// 2. Latar — tunggu tarikan selesai atau habis batasnya, baru [isDone] +
///    `onComplete`, pengingat tagihan, dan dorongan. Kesimpulan yang ditulis
///    ke data (vonis tantangan, StreakMeta) menunggu [isDone].
class BootstrapCoordinator {
  BootstrapCoordinator({
    required SyncUserSettingsUseCase syncUserSettings,
    required AuthRepository authRepository,
    required OnboardingGate gate,
    required GoalRepository goalRepository,
    required BillRepository billRepository,
    required BillReminderScheduler billReminderScheduler,
    required BillReminderSettingsDatasource billReminderSettings,
    required StreakRepository streakRepository,
    required ChallengeRepository challengeRepository,
    required SplitRepository splitRepository,
    required CategoryRepository categoryRepository,
    required BudgetRepository budgetRepository,
    required DataOwnerGuard dataOwner,
    required SessionGuard session,
    required void Function() onComplete,
    Duration stepTimeout = const Duration(seconds: 3),
    Stream<bool>? connectivityChanges,
  }) : _syncUserSettings = syncUserSettings,
       _authRepository = authRepository,
       _gate = gate,
       _goals = goalRepository,
       _bills = billRepository,
       _billScheduler = billReminderScheduler,
       _billReminderSettings = billReminderSettings,
       _streak = streakRepository,
       _challenge = challengeRepository,
       _splits = splitRepository,
       _kategori = _Pemulihan(categoryRepository.syncCategoriesFromRemote),
       _limit = _Pemulihan(budgetRepository.syncBudgetLimitsFromRemote),
       _dataOwner = dataOwner,
       _session = session,
       _onComplete = onComplete,
       _stepTimeout = stepTimeout {
    _langganan = connectivityChanges?.listen((tersambung) {
      if (tersambung) _ulangiYangGagal();
    }, onError: _recordNonFatal);
  }

  final SyncUserSettingsUseCase _syncUserSettings;
  final AuthRepository _authRepository;
  final OnboardingGate _gate;
  final GoalRepository _goals;
  final BillRepository _bills;
  final BillReminderScheduler _billScheduler;
  final BillReminderSettingsDatasource _billReminderSettings;
  final StreakRepository _streak;
  final ChallengeRepository _challenge;
  final SplitRepository _splits;
  final _Pemulihan _kategori;
  final _Pemulihan _limit;
  final DataOwnerGuard _dataOwner;
  final SessionGuard _session;
  final void Function() _onComplete;
  final Duration _stepTimeout;

  StreamSubscription<bool>? _langganan;

  Future<void>? _inflight;
  bool _ensureBerjalan = false;

  /// Pemilik data sudah diikat di sesi ini. Selama `false`, tidak satu pun
  /// tarikan boleh jalan (V1).
  bool _terikat = false;

  /// Naik di [reset] dan [retry]; pekerjaan latar generasi lama berhenti di
  /// langkah berikutnya.
  int _generasi = 0;

  bool _done = false;

  /// Tarikan sudah selesai atau habis batas tunggunya. BUKAN "tarikan sukses":
  /// pengguna offline tidak boleh tertahan.
  bool get isDone => _done;

  Future<void> _latarTerakhir = Future.value();

  /// Selesai saat semua pekerjaan latar yang sudah dimulai selesai.
  @visibleForTesting
  Future<void> get settled => _latarTerakhir;

  /// Idempoten: jalan SEKALI per sesi; panggilan berikutnya menunggu Future yang sama.
  Future<void> ensure() => _inflight ??= _run();

  Future<void> _run() async {
    final generasi = _generasi;
    _ensureBerjalan = true;
    try {
      // V1 — pemilik data DULU, gagal-tertutup: data milik akun lain tak boleh
      // tampil atau dicampur restore.
      await _dataOwner.bindCurrentUser();
      if (generasi != _generasi) return;
      _terikat = true;
      final token = _session.capture();
      if (token == null) return;

      final lokalLengkap = await _gate.isLocalComplete();
      if (!_masihSah(generasi, token)) return;

      final tarikan = Future.wait([_gate.pull(), _restore()]);
      _mulaiLatar(generasi, token, tarikan);
      if (!lokalLengkap) {
        await tarikan.timeout(_stepTimeout, onTimeout: () => const []);
      }
    } finally {
      if (generasi == _generasi) _ensureBerjalan = false;
    }
  }

  /// Tarik ulang di sesi yang sama ("Coba lagi"). Selesai saat tarikan penentu
  /// onboarding selesai; sisanya di latar.
  Future<void> retry() {
    if (_ensureBerjalan) return _inflight!;
    // Tersegel = logout sedang berjalan. Mengikat ulang di sini akan membuka
    // lagi segelnya.
    final token = _session.capture();
    if (token == null) return Future.value();
    if (!_terikat) {
      // Belum pernah terikat (atau pengikatannya gagal): ulangi dari awal,
      // jangan menarik di atas data yang pemiliknya belum pasti.
      _inflight = null;
      return ensure();
    }
    final generasi = ++_generasi;
    final penentu = _gate.pull();
    _mulaiLatar(generasi, token, Future.wait([penentu, _restore()]));
    return penentu;
  }

  bool _masihSah(int generasi, SessionToken token) =>
      generasi == _generasi && _session.isCurrent(token);

  /// Pemulihan data akun selain penentu onboarding, paralel. Tiap tarikan
  /// punya batas sendiri dan gagal sendiri; tidak pernah melempar.
  Future<void> _restore() => Future.wait([
    _aman(() => _syncUserSettings(const NoParams())),
    _aman(_authRepository.ensureProfile),
    _aman(_goals.syncGoalsFromRemote),
    _aman(_bills.syncBillsFromRemote),
    _aman(_streak.syncMarksFromRemote),
    _aman(_challenge.syncChallengesFromRemote),
    // A3 §6.5 — `timeout` = batas tunggu, bukan pembatalan: sisa halaman
    // lanjut di latar belakang, dijaga SessionGuard (§6.4d).
    _aman(_splits.syncSplitsFromRemote),
    // §6.2 — hanya baris payloadState ≠ ok (biasanya nol baris).
    _aman(_splits.reevaluatePayloadStates),
    _aman(() => _pulihkan(_kategori)),
    _aman(() => _pulihkan(_limit)),
  ]);

  /// Tarik [p] kecuali sudah berhasil di sesi ini; yang masih berjalan
  /// ditunggu, tidak digandakan.
  Future<void> _pulihkan(_Pemulihan p) async {
    final token = _session.capture();
    if (!_terikat || token == null || p.berhasil) return;
    // Tarikan sesi lain tidak ditunggu: hasilnya akan dibuang.
    if (p.berjalan == null || p.token != token) {
      p.token = token;
      p.berjalan = _jalankan(p, token);
    }
    await p.berjalan;
  }

  /// Hasilnya dibaca dari Future tarikannya sendiri, bukan dari [_aman] yang
  /// berhenti menunggu sesudah `stepTimeout`.
  Future<void> _jalankan(_Pemulihan p, SessionToken token) async {
    var berhasil = false;
    try {
      // `Future.sync`: lemparan sinkron akan mengosongkan `berjalan` sebelum
      // [_pulihkan] sempat mengisinya, dan tarikannya macet selamanya.
      berhasil = (await Future.sync(p.tarik)).isRight();
    } catch (e, s) {
      _recordNonFatal(e, s);
    }
    // [reset] sudah mengosongkan catatannya untuk sesi baru; jawaban sesi lama
    // tidak boleh menyentuhnya.
    if (!_session.isCurrent(token)) return;
    p
      ..berhasil = berhasil
      ..berjalan = null;
  }

  /// App kembali ke depan.
  void onResumed() => _ulangiYangGagal();

  /// Tidak menyentuh [isDone], generasi, `onComplete`, pengingat, atau dorongan:
  /// layar menyegarkan diri dari perubahan tabelnya.
  void _ulangiYangGagal() {
    for (final p in [_kategori, _limit]) {
      unawaited(_pulihkan(p));
    }
  }

  void dispose() {
    unawaited(_langganan?.cancel());
    _langganan = null;
  }

  Future<void> _aman(
    Future<Object?> Function() kerja, [
    Duration? batas,
  ]) async {
    try {
      await kerja().timeout(batas ?? _stepTimeout);
    } catch (e, s) {
      _recordNonFatal(e, s);
    }
  }

  void _mulaiLatar(int generasi, SessionToken token, Future<void> tarikan) {
    _latarTerakhir = Future.wait([
      _latarTerakhir,
      _latar(generasi, token, tarikan),
    ]);
  }

  /// [_masihSah] diperiksa sebelum TIAP langkah: sapuan logout menaikkan epoch
  /// lebih awal daripada [reset], dan sejak itu tidak satu pun langkah boleh
  /// menyentuh perangkat atau cloud atas nama akun lama.
  Future<void> _latar(
    int generasi,
    SessionToken token,
    Future<void> tarikan,
  ) async {
    bool sah() => _masihSah(generasi, token);

    await tarikan;
    if (!sah()) return;
    _done = true;
    try {
      _onComplete();
    } catch (e, s) {
      _recordNonFatal(e, s);
    }

    // Device baru/reinstall langsung dapat pengingat tagihan tanpa perlu
    // membuka halaman Tagihan dulu.
    await _aman(() => _jadwalkanPengingat(token));

    // Dorongan punya anggaran waktu sendiri (D-9): N panggilan jaringan
    // berurutan tidak muat di `stepTimeout`.
    const batasDorong = Duration(seconds: 15);
    if (!sah()) return;
    await _aman(_streak.pushPendingMarks, batasDorong);
    if (!sah()) return;
    await _aman(_challenge.pushPendingChallenges, batasDorong);
  }

  Future<void> _jadwalkanPengingat(SessionToken token) async {
    final hasil = await _bills.watchActiveBills().first.timeout(_stepTimeout);
    final aktif = hasil.fold((_) => null, (bills) => bills);
    if (aktif == null) return;
    final settings = await _billReminderSettings.read();
    // Hanya SESI, bukan generasi: `retry()` di akun yang sama tidak membuat
    // jadwal ini salah, dan membatalkannya bisa menghapus pengingat yang baru
    // dipasang generasi berikutnya (ID-nya sama).
    bool masihSah() => _session.isCurrent(token);
    if (!masihSah()) return;
    await _billScheduler.rescheduleAll(
      aktif,
      globalDaysBefore: settings.daysBefore,
      globalHour: settings.hour,
      masihSah: masihSah,
    );
  }

  /// Dipanggil saat logout agar user berikutnya bootstrap dari awal.
  void reset() {
    _generasi++;
    _inflight = null;
    _ensureBerjalan = false;
    _terikat = false;
    _done = false;
    _kategori.reset();
    _limit.reset();
    _gate.reset();
  }

  static void _recordNonFatal(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
    } catch (_) {}
  }
}

/// Satu tarikan yang diulang sampai berhasil sekali per sesi.
class _Pemulihan {
  _Pemulihan(this.tarik);

  final Future<Either<Failure, int>> Function() tarik;
  bool berhasil = false;
  Future<void>? berjalan;

  /// Sesi milik [berjalan].
  SessionToken? token;

  void reset() {
    berhasil = false;
    berjalan = null;
    token = null;
  }
}
