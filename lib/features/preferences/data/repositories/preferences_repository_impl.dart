import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_local_datasource.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_remote_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';

class PreferencesRepositoryImpl implements PreferencesRepository {
  PreferencesRepositoryImpl({
    required PreferencesLocalDatasource local,
    required PreferencesRemoteDatasource remote,
    required SessionGuard session,
    Duration mirrorTimeout = const Duration(seconds: 5),
  }) : _local = local,
       _remote = remote,
       _session = session,
       _mirrorTimeout = mirrorTimeout;

  final PreferencesLocalDatasource _local;
  final PreferencesRemoteDatasource _remote;
  final SessionGuard _session;

  /// `set()` menunggu jawaban server: tanpa batas, simpan form menggantung
  /// selama koneksi putus.
  final Duration _mirrorTimeout;

  // Menyerap kegagalan Crashlytics saat unit test (tak ada Firebase app di
  // environment test). Pola konsisten dengan auth_remote_datasource.dart.
  static void _logError(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  @override
  Future<PreferencesEntity> read() async {
    final local = await _local.read();
    return local ?? PreferencesEntity.defaults;
  }

  @override
  Future<Either<Failure, Unit>> save(PreferencesEntity prefs) async {
    try {
      await _local.write(prefs); // canonical dulu
    } catch (e, s) {
      _logError(e, s);
      return const Left(CacheFailure('Gagal menyimpan preferensi.'));
    }
    try {
      await _remote.mirror(prefs).timeout(_mirrorTimeout); // best-effort
      // T-1: mirror sukses → tandai clean. Gagal → biarkan dirty (retry di launch
      // jalur A) agar perubahan offline tetap tersinkron, tanpa re-mirror tiap launch.
      await _local.markMirrored(DateTime.now().millisecondsSinceEpoch);
    } catch (e, s) {
      _logError(
        e,
        s,
      ); // non-fatal — local sudah tersimpan (tetap dirty → retry)
    }
    return const Right(unit);
  }

  @override
  Future<Either<Failure, Unit>> syncOnLaunch({
    required bool budgetOnboardingCompleted,
  }) async {
    try {
      final local = await _local.read() ?? PreferencesEntity.defaults;

      // (A) Local SUDAH otoritatif (§5: read-back HANYA saat local belum selesai).
      //     T-1 anti-clobber: JANGAN re-mirror tiap launch — itu menimpa cloud yg
      //     mungkin lebih baru dari device lain (last-launch-wins). Mirror HANYA bila
      //     local "dirty" (save yg mirror-nya belum sukses). Bersih → cloud tak disentuh.
      //     Mirror tetap di BACKGROUND (unawaited) → splash TAK menunggu (F-D3).
      //     Ratchet terjaga: remote tak pernah menurunkan profileCompleted true→false.
      if (local.profileCompleted) {
        if (await _local.hasPendingMirror()) {
          unawaited(_mirrorBestEffort(local));
        }
        return const Right(unit);
      }

      // Bootstrap: local belum selesai → pulihkan dari remote (reinstall/swap).
      // Token ditangkap SEBELUM tarikan; jawaban sesi lama ditolak di dalam
      // transaksi `seed`.
      final token = _session.capture();
      if (token == null) return const Left(SessionChangedFailure());
      void ensureCurrent() => _session.ensureCurrent(token);

      // KRUSIAL (F-D1): ada TIGA jawaban — ada / terbukti tidak ada (`null`) /
      // GAGAL (melempar → (D)). Jangan runtuhkan jadi dua: itulah yang membuat
      // form kosong terbuka dan menimpa profil cloud.
      final remote = await _remote.fetch();

      if (remote != null) {
        // (B) Remote selesai & VALID → ratchet UP. Local kini salinan setia,
        //     jadi langsung bertanda terkirim (T-1).
        // (C) Remote ADA tapi belum selesai / zonanya bukan IANA → isian yang
        //     ada masuk ke lokal supaya form terbuka TERISI. JANGAN mirror
        //     (F-D2): full-doc set akan menimpa progres device lain.
        final valid = _isProfileValid(remote);
        await _local.seed(
          valid
              ? remote
              : remote.copyWith(
                  profileCompleted: false,
                  timezone: PreferencesEntity.defaults.timezone,
                ),
          ensureCurrent: ensureCurrent,
          mirroredAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        return const Right(unit);
      }

      // (E) Cloud TERBUKTI kosong + budget selesai → smart-default akun lama
      //     (§9): user selesai budget sebelum fitur profil ada, JANGAN paksa
      //     ulang. Mirror hanya bila barisnya benar-benar ditulis (kalau tidak,
      //     pengguna baru saja menyimpan formnya sendiri) dan sesinya masih
      //     sama. Unawaited: tunggu tak bergantung padanya.
      if (budgetOnboardingCompleted) {
        final defaulted = local.copyWith(profileCompleted: true);
        final ditulis = await _local.seed(
          defaulted,
          ensureCurrent: ensureCurrent,
        );
        if (ditulis && _session.isCurrent(token)) {
          unawaited(_mirrorBestEffort(defaulted));
        }
      }

      // (F) User baru, cloud kosong, budget belum → biarkan needsProfile.
      return const Right(unit);
    } on SessionChangedException {
      return const Left(SessionChangedFailure());
    } catch (e, s) {
      // (D) Status cloud BELUM DIKETAHUI. Tidak menulis apa pun, dan pemanggil
      //     tidak boleh membuka form kosong (#319).
      _logError(e, s);
      return const Left(ServerFailure('Profil belum bisa dimuat.'));
    }
  }

  /// F-D4 — gerbang di sisi KONSUMSI: zona harus berbentuk IANA ("Asia/Jakarta"),
  /// karena seluruh batas hari dan minggu dihitung darinya. Isian lain TIDAK jadi
  /// syarat: kota memang opsional di form, dan cabang (E) sendiri menulis profil
  /// bawaan yang selesai. Aturan lama menuntut kota atau zona bukan bawaan,
  /// sehingga profil sah tanpa kota dipaksa diisi ulang (#321).
  bool _isProfileValid(PreferencesEntity p) => p.timezone.contains('/');

  /// Mirror dgn timeout + swallow. SELALU dipanggil via `unawaited(...)` di jalur
  /// launch — JANGAN pernah menggantung splash (A2/F-D3) atau menggagalkan launch.
  Future<void> _mirrorBestEffort(PreferencesEntity prefs) async {
    try {
      await _remote.mirror(prefs).timeout(_mirrorTimeout);
      // T-1: mirror sukses → tandai clean agar launch berikutnya tak mirror ulang.
      await _local.markMirrored(DateTime.now().millisecondsSinceEpoch);
    } catch (e, s) {
      _logError(e, s);
    }
  }
}
