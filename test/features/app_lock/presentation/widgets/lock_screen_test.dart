// test/features/app_lock/presentation/widgets/lock_screen_test.dart
import 'dart:async';
import 'package:bloc_test/bloc_test.dart'; // MockBloc — WAJIB, tanpa ini tak compile
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/app_lock/domain/entities/app_lock_config.dart';
import 'package:penyintas_app/features/app_lock/domain/repositories/app_lock_repository.dart';
import 'package:penyintas_app/features/app_lock/presentation/cubit/app_lock_cubit.dart';
import 'package:penyintas_app/features/app_lock/presentation/cubit/app_lock_state.dart';
import 'package:penyintas_app/features/app_lock/presentation/widgets/lock_screen.dart';
import 'package:penyintas_app/features/app_lock/presentation/widgets/pin_keypad.dart';
import 'package:penyintas_app/features/auth/domain/entities/user_entity.dart';
import 'package:penyintas_app/features/auth/presentation/bloc/auth_bloc.dart';

class _MockRepo extends Mock implements AppLockRepository {}

class _Perubahan extends Mock implements UnsentChanges {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _SyncL10nDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _SyncL10nDelegate(this._value);
  final AppLocalizations _value;
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<AppLocalizations> load(Locale locale) async => _value;
  @override
  bool shouldReload(_) => false;
}

void main() {
  late AppLocalizations l10n;
  late _MockRepo repo;
  late StreamController<String?> uidCtrl;
  late _MockAuthBloc authBloc;
  late StreamController<AuthState> authCtrl;
  late _Perubahan perubahan;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    l10n = await AppLocalizations.delegate.load(const Locale('id'));
  });

  setUp(() {
    repo = _MockRepo();
    uidCtrl = StreamController<String?>.broadcast();
    authBloc = _MockAuthBloc();
    authCtrl = StreamController<AuthState>.broadcast();
    whenListen(authBloc, authCtrl.stream, initialState: const AuthInitial());
    perubahan = _Perubahan();
    when(() => perubahan.trySend()).thenAnswer((_) async {});
    when(() => perubahan.hasAny()).thenAnswer((_) async => false);
    GetIt.instance.registerSingleton<UnsentChanges>(perubahan);
    when(() => repo.readConfig()).thenAnswer(
      (_) async => const AppLockConfig(
        enabled: true,
        hasPin: true,
        biometricEnabled: false,
        ownerUid: 'u1',
      ),
    );
    when(() => repo.isBiometricAvailable()).thenAnswer((_) async => false);
    when(() => repo.getFailedAttempts()).thenAnswer((_) async => 0);
    when(() => repo.getLockedUntilMs()).thenAnswer((_) async => 0);
    when(() => repo.resetFailedAttempts()).thenAnswer((_) async {});
    when(() => repo.verifyPin(any())).thenAnswer((_) async => true);
  });

  tearDown(() {
    uidCtrl.close();
    authCtrl.close();
    GetIt.instance.unregister<UnsentChanges>();
  });

  Future<AppLockCubit> pumpLock(WidgetTester tester) async {
    final cubit = AppLockCubit(
      repo: repo,
      currentUid: () => 'u1',
      uidChanges: uidCtrl.stream,
    );
    await cubit.init();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AppLockCubit>.value(value: cubit),
          BlocProvider<AuthBloc>.value(value: authBloc),
        ],
        child: MaterialApp(
          localizationsDelegates: [_SyncL10nDelegate(l10n)],
          locale: const Locale('id'),
          home: const LockScreen(),
        ),
      ),
    );
    await tester.pump();
    return cubit;
  }

  /// Beberapa frame tanpa `pumpAndSettle`: indikator logout beranimasi terus
  /// sampai gate melepas layar ini.
  Future<void> jeda(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// "Lupa PIN?" → konfirmasi (antrean kosong → langsung minta logout).
  /// [mulai] = bloc langsung mengumumkan prosesnya berjalan.
  Future<void> lupaPin(WidgetTester tester, {bool mulai = true}) async {
    await tester.tap(find.text(l10n.applockForgot));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.applockForgotConfirm));
    await jeda(tester);
    if (!mulai) return;
    authCtrl.add(const SignOutInProgress());
    await jeda(tester);
  }

  void tombolHidup(WidgetTester tester, bool hidup) {
    expect(tester.widget<PinKeypad>(find.byType(PinKeypad)).enabled, hidup);
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      hidup ? isNotNull : isNull,
    );
  }

  Future<void> selesaiLogout(
    WidgetTester tester, [
    AuthState hasil = const Unauthenticated(),
  ]) async {
    authCtrl.add(hasil);
    await jeda(tester);
  }

  testWidgets('menampilkan judul "Masukkan PIN" & tombol Lupa PIN', (
    tester,
  ) async {
    await pumpLock(tester);
    expect(find.text(l10n.applockEnterTitle), findsOneWidget);
    expect(find.text(l10n.applockForgot), findsOneWidget);
  });

  testWidgets('memasukkan 6 digit benar → cubit unlocked', (tester) async {
    final cubit = await pumpLock(tester);
    for (final d in ['1', '2', '3', '4', '5', '6']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pump();
    expect(cubit.state, isA<AppLockUnlocked>());
  });

  testWidgets('tap Lupa PIN → konfirmasi → forgotPin + SignOutRequested', (
    tester,
  ) async {
    when(() => repo.disableLock()).thenAnswer((_) async {});
    await pumpLock(tester);
    await lupaPin(tester);
    await selesaiLogout(tester);
    verify(() => repo.disableLock()).called(1);
    verify(() => authBloc.add(const SignOutRequested())).called(1);
  });

  testWidgets('tombol retry biometrik tampil & memicu authenticateBiometric', (
    tester,
  ) async {
    when(() => repo.readConfig()).thenAnswer(
      (_) async => const AppLockConfig(
        enabled: true,
        hasPin: true,
        biometricEnabled: true,
        ownerUid: 'u1',
      ),
    );
    when(() => repo.isBiometricAvailable()).thenAnswer((_) async => true);
    when(
      () => repo.authenticateBiometric(any()),
    ).thenAnswer((_) async => false);
    await pumpLock(tester);
    expect(find.byIcon(Icons.fingerprint), findsOneWidget);
    await tester.tap(find.byIcon(Icons.fingerprint));
    await tester.pump();
    // 2× — auto-prompt saat mount + retry manual via tombol.
    verify(() => repo.authenticateBiometric(any())).called(2);
  });

  testWidgets(
    'lockout aktif → keypad disabled + countdown tampil, tap keypad tidak memicu verifyPin',
    (tester) async {
      when(() => repo.getFailedAttempts()).thenAnswer((_) async => 5);
      final lockedUntil = DateTime.now().millisecondsSinceEpoch + 30000;
      when(() => repo.getLockedUntilMs()).thenAnswer((_) async => lockedUntil);
      await pumpLock(tester);

      // Countdown tampil — cocokkan pola teksnya (bukan angka detik persis,
      // karena ceil() bisa 29/30 tergantung timing eksekusi test) via getter
      // resmi applockLockedWait.
      final countdownPattern = RegExp(
        RegExp.escape(l10n.applockLockedWait(999)).replaceAll('999', r'\d+'),
      );
      expect(find.textContaining(countdownPattern), findsOneWidget);

      // Keypad harus disabled selama lockout. Dicek langsung ke prop
      // PinKeypad.enabled — bukan cuma lewat verifyNever di bawah, karena
      // `_onDigit` di LockScreen punya guard kedua (lockedSeconds > 0) yang
      // tetap menahan submitPin walau keypad "dipaksa" enabled oleh regresi.
      final keypad = tester.widget<PinKeypad>(find.byType(PinKeypad));
      expect(keypad.enabled, isFalse);

      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      verifyNever(() => repo.verifyPin(any()));
    },
  );

  testWidgets(
    'lockout aktif → tombol Lupa PIN tetap bisa ditekan (jalan keluar satu-satunya)',
    (tester) async {
      when(() => repo.getFailedAttempts()).thenAnswer((_) async => 5);
      when(
        () => repo.getLockedUntilMs(),
      ).thenAnswer((_) async => DateTime.now().millisecondsSinceEpoch + 30000);
      when(() => repo.disableLock()).thenAnswer((_) async {});
      await pumpLock(tester);
      await lupaPin(tester);
      await selesaiLogout(tester);
      verify(() => repo.disableLock()).called(1);
      verify(() => authBloc.add(const SignOutRequested())).called(1);
    },
  );

  testWidgets(
    'T25.6 · P18: antrean berisi → "Tunggu dulu" → PIN UTUH (disableLock TAK dipanggil) & tetap terkunci',
    (tester) async {
      when(() => repo.disableLock()).thenAnswer((_) async {});
      when(() => perubahan.hasAny()).thenAnswer((_) async => true);
      final cubit = await pumpLock(tester);
      await tester.tap(find.text(l10n.applockForgot));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.applockForgotConfirm));
      await tester.pumpAndSettle();
      expect(find.text(l10n.logoutPendingTitle), findsOneWidget);
      await tester.tap(find.text(l10n.logoutPendingWait));
      await tester.pumpAndSettle();
      verifyNever(() => repo.disableLock());
      verifyNever(() => authBloc.add(const SignOutRequested()));
      expect(cubit.state, isA<AppLockLocked>());
      expect(find.text(l10n.applockEnterTitle), findsOneWidget);
    },
  );

  testWidgets(
    'T25.7 · antrean berisi → "Keluar saja" → SignOutRequested DULU, disableLock sesudah berhasil',
    (tester) async {
      when(() => repo.disableLock()).thenAnswer((_) async {});
      when(() => perubahan.hasAny()).thenAnswer((_) async => true);
      await pumpLock(tester);
      await tester.tap(find.text(l10n.applockForgot));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.applockForgotConfirm));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.logoutPendingLeave));
      await jeda(tester);
      authCtrl.add(const SignOutInProgress());
      await selesaiLogout(tester);
      verifyInOrder([
        () => authBloc.add(const SignOutRequested()),
        () => repo.disableLock(),
      ]);
    },
  );

  testWidgets(
    'T25.12 · menutup dialog peringatan lewat ketukan di luar → PIN utuh, tetap terkunci',
    (tester) async {
      when(() => repo.disableLock()).thenAnswer((_) async {});
      when(() => perubahan.hasAny()).thenAnswer((_) async => true);
      final cubit = await pumpLock(tester);
      await tester.tap(find.text(l10n.applockForgot));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.applockForgotConfirm));
      await tester.pumpAndSettle();
      expect(find.text(l10n.logoutPendingTitle), findsOneWidget);
      await tester.tapAt(const Offset(2, 2)); // barrier, di luar dialog
      await tester.pumpAndSettle();
      expect(find.text(l10n.logoutPendingTitle), findsNothing);
      verifyNever(() => repo.disableLock());
      verifyNever(() => authBloc.add(const SignOutRequested()));
      expect(cubit.state, isA<AppLockLocked>());
      expect(find.text(l10n.applockEnterTitle), findsOneWidget);
    },
  );

  testWidgets(
    'K1 · selama logout berjalan kunci TETAP aktif, ada indikator, semua tombol mati',
    (tester) async {
      when(() => repo.disableLock()).thenAnswer((_) async {});
      final cubit = await pumpLock(tester);
      await lupaPin(tester);

      verify(() => authBloc.add(const SignOutRequested())).called(1);
      verifyNever(() => repo.disableLock());
      expect(cubit.state, isA<AppLockLocked>());
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<PinKeypad>(find.byType(PinKeypad)).enabled, isFalse);
      expect(
        tester.widget<TextButton>(find.byType(TextButton)).onPressed,
        isNull,
      );
      for (final d in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(d), warnIfMissed: false);
        await tester.pump();
      }
      verifyNever(() => repo.verifyPin(any()));
    },
  );

  testWidgets(
    'K2 · logout gagal → kunci tak disentuh, pesan tampil, bisa dicoba lagi',
    (tester) async {
      when(() => repo.disableLock()).thenAnswer((_) async {});
      final cubit = await pumpLock(tester);
      await lupaPin(tester);
      await selesaiLogout(tester, const AuthError('gagal hapus data'));

      verifyNever(() => repo.disableLock());
      expect(cubit.state, isA<AppLockLocked>());
      expect(find.text('gagal hapus data'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.widget<PinKeypad>(find.byType(PinKeypad)).enabled, isTrue);

      await lupaPin(tester);
      await selesaiLogout(tester);
      verify(() => authBloc.add(const SignOutRequested())).called(2);
      verify(() => repo.disableLock()).called(1);
    },
  );

  testWidgets(
    'K3 · layar kunci sudah dilepas saat logout selesai → PIN tetap dihapus',
    (tester) async {
      when(() => repo.disableLock()).thenAnswer((_) async {});
      await pumpLock(tester);
      await lupaPin(tester);
      // Gate melepas LockScreen begitu uid hilang, bisa sebelum bloc selesai.
      await tester.pumpWidget(const SizedBox.shrink());
      await selesaiLogout(tester);
      verify(() => repo.disableLock()).called(1);
    },
  );

  testWidgets('K4 · tombol biometrik ikut mati selama logout', (tester) async {
    when(() => repo.readConfig()).thenAnswer(
      (_) async => const AppLockConfig(
        enabled: true,
        hasPin: true,
        biometricEnabled: true,
        ownerUid: 'u1',
      ),
    );
    when(() => repo.isBiometricAvailable()).thenAnswer((_) async => true);
    when(
      () => repo.authenticateBiometric(any()),
    ).thenAnswer((_) async => false);
    when(() => repo.disableLock()).thenAnswer((_) async {});
    await pumpLock(tester);
    await lupaPin(tester);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.fingerprint),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('layar kunci: hapus akun gagal selagi menunggu → keypad dan '
      '"Lupa PIN?" hidup, PIN utuh', (tester) async {
    when(() => repo.disableLock()).thenAnswer((_) async {});
    await pumpLock(tester);
    authCtrl.add(const DeleteAccountInProgress());
    await jeda(tester);
    tombolHidup(tester, false);
    await selesaiLogout(tester, const DeleteAccountFailure('Password salah.'));
    tombolHidup(tester, true);
    verifyNever(() => repo.disableLock());
  });

  testWidgets('layar kunci: hapus akun mendahului permintaan keluar lalu '
      'gagal → pesannya tampil, permintaan lama tidak menghapus PIN '
      'belakangan', (tester) async {
    when(() => repo.disableLock()).thenAnswer((_) async {});
    await pumpLock(tester);
    await lupaPin(tester, mulai: false);
    authCtrl.add(const DeleteAccountInProgress());
    await jeda(tester);
    await selesaiLogout(tester, const DeleteAccountFailure('Password salah.'));
    expect(find.text('Password salah.'), findsOneWidget);
    // Keluar yang ini tidak berasal dari "Lupa PIN?".
    await selesaiLogout(tester);
    verifyNever(() => repo.disableLock());
  });

  testWidgets(
    'layar kunci: hapus akun belum pasti selagi menunggu → PIN utuh',
    (tester) async {
      when(() => repo.disableLock()).thenAnswer((_) async {});
      await pumpLock(tester);
      await lupaPin(tester);
      await selesaiLogout(tester, const DeleteAccountPending());
      await selesaiLogout(tester);
      verifyNever(() => repo.disableLock());
      tombolHidup(tester, true);
    },
  );

  testWidgets('layar kunci: Authenticated dari reload tiba sebelum proses '
      'keluar → tetap menunggu, PIN dihapus', (tester) async {
    when(() => repo.disableLock()).thenAnswer((_) async {});
    await pumpLock(tester);
    await lupaPin(tester, mulai: false);
    authCtrl.add(
      Authenticated(
        UserEntity(
          uid: 'u1',
          email: 'a@b.c',
          displayName: 'A',
          createdAt: DateTime(2026),
        ),
      ),
    );
    await jeda(tester);
    authCtrl.add(const SignOutInProgress());
    await selesaiLogout(tester);
    verify(() => repo.disableLock()).called(1);
  });
}
