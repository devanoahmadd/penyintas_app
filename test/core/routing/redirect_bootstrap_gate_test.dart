// test/core/routing/redirect_bootstrap_gate_test.dart
// Temuan 1 / T-3: bukti redirectForAuthedUser() men-`await ensure()` SEBELUM
// guard.status() → jalur fresh-login (reinstall, tak lewat splash) tertutup.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/routing/app_router.dart';
import 'package:penyintas_app/core/routing/bootstrap_coordinator.dart';
import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/core/routing/onboarding_guard.dart';
import 'package:penyintas_app/core/routing/onboarding_status.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';

import '../../helpers/penentu_hapus_akun_tiruan.dart';

class _MockCoordinator extends Mock implements BootstrapCoordinator {}

class _MockGuard extends Mock implements OnboardingGuard {}

class _Gate extends Fake with ChangeNotifier implements OnboardingGate {}

class _GalatBocor implements Exception {
  @override
  String toString() => 'SqliteException: parameters: uid-Budi, Budi';
}

void main() {
  final sl =
      GetIt.instance; // sama dgn `sl` injection_container — app & test berbagi
  late _MockCoordinator coordinator;
  late _MockGuard guard;
  late PenentuHapusAkunTiruan penentu;
  final order = <String>[];

  setUp(() {
    order.clear();
    coordinator = _MockCoordinator();
    guard = _MockGuard();
    var seeded =
        false; // bootstrap memulihkan profil dari cloud (simulasi reinstall)
    when(() => coordinator.ensure()).thenAnswer((_) async {
      order.add('ensure');
      seeded = true; // ensure() men-seed profileCompleted=true (remote-true)
    });
    when(() => guard.status()).thenAnswer((_) async {
      order.add('status');
      // local fresh = needsProfile; hanya 'done' BILA ensure() sudah men-seed lebih dulu.
      return seeded ? OnboardingStatus.done : OnboardingStatus.needsProfile;
    });
    sl.registerSingleton<BootstrapCoordinator>(coordinator);
    sl.registerSingleton<OnboardingGuard>(guard);
    penentu = PenentuHapusAkunTiruan();
    sl.registerSingleton<AccountDeletionResolver>(penentu);
  });
  tearDown(() => sl.reset());

  test(
    'redirectForAuthedUser: ensure() SEBELUM guard → BUKAN /profile-setup (Temuan 1)',
    () async {
      final result = await redirectForAuthedUser('/dashboard');
      // Urutan: ensure() harus selesai sebelum guard memutuskan. Kalau `await ensure()`
      // dihapus, guard jalan saat seeded=false → needsProfile → '/profile-setup' → GAGAL.
      expect(order, [
        'ensure',
        'status',
      ], reason: 'bootstrap harus SELESAI sebelum guard memutuskan');
      expect(
        result,
        isNot('/profile-setup'),
        reason:
            'profil dipulihkan ensure() → fresh-login tak memantul ke profile-setup',
      );
      expect(
        result,
        anyOf(isNull, '/dashboard'),
      ); // status done @ /dashboard → null
    },
  );

  test(
    'T14A.8 · V1: ensure() gagal (asinkron maupun sinkron) → /login, status() tak dipanggil',
    () async {
      when(
        () => coordinator.ensure(),
      ).thenAnswer((_) async => throw StateError('sapuan gagal'));
      expect(await redirectForAuthedUser('/dashboard'), '/login');
      when(() => coordinator.ensure()).thenThrow(StateError('sapuan gagal'));
      expect(await redirectForAuthedUser('/dashboard'), '/login');
      verifyNever(() => guard.status());
    },
  );

  test(
    'T14A.9 · §7.2: galat bind yang memuat isi tak tercatat mentah',
    () async {
      when(
        () => coordinator.ensure(),
      ).thenAnswer((_) async => throw _GalatBocor());
      final dicatat = <Object>[];
      final hasil = await redirectForAuthedUser(
        '/dashboard',
        recordError: (e, _) => dicatat.add(e),
      );
      expect(hasil, '/login');
      expect(dicatat, hasLength(1));
      expect(dicatat.single.toString(), isNot(contains('Budi')));
      expect(dicatat.single.toString(), contains('_GalatBocor'));
    },
  );

  group('hapus akun belum pasti', () {
    test('menunggu → deletionPendingRoute dari lokasi mana pun, ensure tidak '
        'dipanggil', () async {
      for (final w in [
        DeletionWait.checking,
        DeletionWait.unknown,
        DeletionWait.incomplete,
      ]) {
        penentu.wait = w;
        for (final dari in ['/dashboard', '/login', '/bills', '/onboarding']) {
          expect(await redirectForAuthedUser(dari), deletionPendingRoute);
        }
        expect(await redirectForAuthedUser(deletionPendingRoute), isNull);
      }
      expect(order, isEmpty);
    });

    test('selesai menunggu di rute itu → /dashboard sesudah ensure', () async {
      expect(await redirectForAuthedUser(deletionPendingRoute), '/dashboard');
      expect(order, ['ensure', 'status']);
    });

    test('router memeriksa ulang saat status hapus akun berubah', () {
      sl.registerSingleton<OnboardingGate>(_Gate());
      final pemicu = pemicuRouter(const Stream<Object?>.empty());
      var dipanggil = 0;
      pemicu.addListener(() => dipanggil++);
      penentu.wait = DeletionWait.unknown;
      expect(dipanggil, 1);
    });
  });

  group('status → rute', () {
    void status(OnboardingStatus s) =>
        when(() => guard.status()).thenAnswer((_) async => s);

    test('unknown → /data-belum-termuat; sudah di sana → null', () async {
      status(OnboardingStatus.unknown);
      for (final dari in [
        '/dashboard',
        '/login',
        '/onboarding',
        '/profile-setup',
      ]) {
        expect(await redirectForAuthedUser(dari), '/data-belum-termuat');
      }
      expect(await redirectForAuthedUser('/data-belum-termuat'), isNull);
    });

    test('done dari /data-belum-termuat → /dashboard', () async {
      status(OnboardingStatus.done);
      expect(await redirectForAuthedUser('/data-belum-termuat'), '/dashboard');
    });

    test('needsProfile dan needsBudget dari /data-belum-termuat → '
        'formnya', () async {
      status(OnboardingStatus.needsProfile);
      expect(
        await redirectForAuthedUser('/data-belum-termuat'),
        '/profile-setup',
      );
      status(OnboardingStatus.needsBudget);
      expect(await redirectForAuthedUser('/data-belum-termuat'), '/onboarding');
    });
  });
}
