import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_theme.dart';
import 'package:penyintas_app/features/app_lock/presentation/cubit/app_lock_cubit.dart';
import 'package:penyintas_app/features/app_lock/presentation/cubit/app_lock_state.dart';
import 'package:penyintas_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:penyintas_app/features/auth/presentation/widgets/sign_out_overlay.dart';

import '../../../split/presentation/split_test_app.dart';

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Kunci extends MockCubit<AppLockState> implements AppLockCubit {}

void main() {
  late AppLocalizations id;
  late AppLocalizations en;
  late StreamController<AuthState> state;
  late _Auth auth;
  late _Kunci kunci;
  var ketukan = 0;

  setUpAll(() async {
    id = await muatL10n();
    en = await muatL10n('en');
  });

  setUp(() {
    ketukan = 0;
    state = StreamController.broadcast();
    auth = _Auth();
    kunci = _Kunci();
    whenListen(auth, state.stream, initialState: const AuthInitial());
    whenListen(
      kunci,
      const Stream<AppLockState>.empty(),
      initialState: const AppLockDisabled(),
    );
  });
  tearDown(() => state.close());

  /// Dipasang di `builder:`, sama seperti app.dart.
  Future<void> pasang(
    WidgetTester t, {
    AppLocalizations? l10n,
    double skala = 1,
    bool tanpaAnimasi = false,
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (c, _) => Scaffold(
            body: TextButton(
              onPressed: () => c.push('/dua'),
              child: const Text('buka'),
            ),
          ),
          routes: [
            GoRoute(
              path: 'dua',
              builder: (_, _) => Scaffold(
                body: Column(
                  children: [
                    const TextField(),
                    TextButton(
                      onPressed: () => ketukan++,
                      child: const Text('tombol'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    final bahasa = l10n ?? id;
    await t.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<AppLockCubit>.value(value: kunci),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          locale: bahasa.locale,
          supportedLocales: const [Locale('id'), Locale('en')],
          localizationsDelegates: [
            SplitTestL10n(bahasa),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: router,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              textScaler: TextScaler.linear(skala),
              disableAnimations: tanpaAnimasi,
            ),
            child: SignOutOverlay(child: child!),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
  }

  /// Tanpa `pumpAndSettle`: indikatornya beranimasi terus.
  Future<void> kirim(WidgetTester t, AuthState s) async {
    state.add(s);
    await t.pump(); // bangun
    await t.pump(); // tick pertama animasi
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> ketuk(WidgetTester t) async {
    await t.tap(find.text('tombol'), warnIfMissed: false);
    await t.pump();
  }

  for (final bahasa in ['id', 'en']) {
    testWidgets('SignOutInProgress ($bahasa): indikator dan teks tampil, '
        'tombol di bawah tidak terpanggil', (t) async {
      await pasang(t, l10n: bahasa == 'id' ? id : en);
      await kirim(t, const SignOutInProgress());
      expect(
        find.text(bahasa == 'id' ? 'Sedang keluar…' : 'Logging out…'),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await ketuk(t);
      expect(ketukan, 0);
    });
  }

  testWidgets('pembaca layar: teks diumumkan, isi di bawah tidak terbaca', (
    t,
  ) async {
    final pegangan = t.ensureSemantics();
    await pasang(t);
    expect(find.semantics.byLabel('tombol'), findsOneWidget);
    await kirim(t, const SignOutInProgress());
    expect(find.semantics.byLabel('tombol'), findsNothing);
    final teks = find.semantics.byLabel('Sedang keluar…').evaluate().single;
    expect(teks, isSemantics(label: 'Sedang keluar…', isLiveRegion: true));
    pegangan.dispose();
  });

  testWidgets('fokus keyboard dilepas selama keluar', (t) async {
    await pasang(t);
    await t.showKeyboard(find.byType(TextField));
    expect(t.testTextInput.isVisible, isTrue);
    await kirim(t, const SignOutInProgress());
    expect(t.testTextInput.isVisible, isFalse);
  });

  testWidgets('DeleteAccountInProgress: tombol di bawah mati, tanpa teks', (
    t,
  ) async {
    await pasang(t);
    await kirim(t, const DeleteAccountInProgress());
    await ketuk(t);
    expect(ketukan, 0);
    expect(find.text('Sedang keluar…'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  for (final bahasa in ['id', 'en']) {
    testWidgets('hapus akun dituntaskan tanpa sheet ($bahasa): indikator dan '
        'teks tampil, lalu pesan selesai', (t) async {
      await pasang(t, l10n: bahasa == 'id' ? id : en);
      await kirim(t, const DeleteAccountInProgress(finalizing: true));
      expect(
        find.text(
          bahasa == 'id'
              ? 'Membersihkan data akun dari HP ini…'
              : 'Removing account data from this phone…',
        ),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await ketuk(t);
      expect(ketukan, 0);

      await kirim(t, const Unauthenticated());
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.widgetWithText(
          SnackBar,
          bahasa == 'id'
              ? 'Permintaan hapus akunmu sudah diproses dan kamu sudah keluar.'
              : 'Your account deletion request was processed and you are '
                    'logged out.',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('hapus akun lewat sheet → pesan selesai urusan sheet', (t) async {
    await pasang(t);
    await kirim(t, const DeleteAccountInProgress());
    await kirim(t, const Unauthenticated());
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Back selama keluar → rute tidak berpindah', (t) async {
    await pasang(t);
    await kirim(t, const SignOutInProgress());
    await t.binding.handlePopRoute();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('tombol'), findsOneWidget);
  });

  testWidgets('Back saat diam → tetap diteruskan ke rute', (t) async {
    await pasang(t);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('tombol'), findsNothing);
    expect(find.text('buka'), findsOneWidget);
  });

  testWidgets('keluar gagal → SnackBar pesan, tombol hidup lagi', (t) async {
    await pasang(t);
    await kirim(t, const SignOutInProgress());
    await kirim(t, const AuthError('Gagal keluar.'));
    expect(find.widgetWithText(SnackBar, 'Gagal keluar.'), findsOneWidget);
    await ketuk(t);
    expect(ketukan, 1);
  });

  testWidgets('keluar gagal saat terkunci → tidak ada SnackBar dari lapisan', (
    t,
  ) async {
    whenListen(
      kunci,
      const Stream<AppLockState>.empty(),
      initialState: const AppLockLocked(),
    );
    await pasang(t);
    await kirim(t, const SignOutInProgress());
    await kirim(t, const AuthError('Gagal keluar.'));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('AuthError dari login → tidak ada SnackBar dari lapisan', (
    t,
  ) async {
    await pasang(t);
    await kirim(t, const AuthLoading());
    await kirim(t, const AuthError('Password salah.'));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('teks 200% pada 320x568 tidak overflow', (t) async {
    layarSempit(t, tinggi: 568);
    await pasang(t, skala: 2);
    await kirim(t, const SignOutInProgress());
    expect(find.text('Sedang keluar…'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('animasi dimatikan → lapisan langsung penuh', (t) async {
    await pasang(t, tanpaAnimasi: true);
    state.add(const SignOutInProgress());
    await t.pump();
    await t.pump();
    final pudar = t.widget<Opacity>(
      find.ancestor(
        of: find.text('Sedang keluar…'),
        matching: find.byType(Opacity),
      ),
    );
    expect(pudar.opacity, 1);
  });

  test('teks putih di atas lapisan tetap terbaca di latar paling terang', () {
    final latar = Color.alphaBlend(SignOutOverlay.latar, Colors.white);
    expect(rasioKontras(Colors.white, latar), greaterThanOrEqualTo(4.5));
  });
}
