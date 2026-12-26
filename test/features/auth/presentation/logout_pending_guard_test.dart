import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:penyintas_app/features/auth/presentation/widgets/logout_pending_guard.dart';

import '../../split/presentation/split_test_app.dart';

class _Perubahan extends Mock implements UnsentChanges {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  late AppLocalizations l10n;
  late _Perubahan perubahan;
  bool? hasil;

  setUpAll(() async => l10n = await muatL10n());
  setUp(() {
    perubahan = _Perubahan();
    hasil = null;
    when(() => perubahan.trySend()).thenAnswer((_) async {});
  });

  /// Memasang tombol pemicu lalu menekannya; TIDAK menunggu dialog ditutup.
  Future<void> pasang(
    WidgetTester tester, {
    Duration batas = const Duration(seconds: 5),
    bool dark = false,
  }) async {
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        dark: dark,
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () async => hasil = await confirmLogoutWithPendingSync(
              c,
              changes: perubahan,
              batas: batas,
            ),
            child: const Text('keluar'),
          ),
        ),
      ),
    );
  }

  Future<void> picu(
    WidgetTester tester, {
    Duration batas = const Duration(seconds: 5),
    bool dark = false,
  }) async {
    await pasang(tester, batas: batas, dark: dark);
    await tester.tap(find.text('keluar'));
    await tester.pumpAndSettle();
  }

  testWidgets('T25.1 · antrean kosong setelah flush → lanjut tanpa dialog', (
    tester,
  ) async {
    when(() => perubahan.hasAny()).thenAnswer((_) async => false);
    await picu(tester);
    expect(hasil, isTrue);
    expect(find.text(l10n.logoutPendingTitle), findsNothing);
    verify(() => perubahan.trySend()).called(1);
  });

  testWidgets('T25.2 · antrean berisi → dialog; "Tunggu dulu" → batal logout', (
    tester,
  ) async {
    when(() => perubahan.hasAny()).thenAnswer((_) async => true);
    await picu(tester);
    expect(find.text(l10n.logoutPendingBody), findsOneWidget);
    await tester.tap(find.text(l10n.logoutPendingWait));
    await tester.pumpAndSettle();
    expect(hasil, isFalse);
  });

  testWidgets('T25.3 · "Keluar saja" → lanjut logout', (tester) async {
    when(() => perubahan.hasAny()).thenAnswer((_) async => true);
    await picu(tester);
    await tester.tap(find.text(l10n.logoutPendingLeave));
    await tester.pumpAndSettle();
    expect(hasil, isTrue);
  });

  testWidgets(
    'T25.4 · flush tak kunjung selesai → batas waktu, lalu tetap cek antrean',
    (tester) async {
      when(
        () => perubahan.trySend(),
      ).thenAnswer((_) => Completer<void>().future);
      when(() => perubahan.hasAny()).thenAnswer((_) async => false);
      await pasang(tester, batas: const Duration(milliseconds: 50));
      await tester.tap(find.text('keluar'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(hasil, isTrue);
    },
  );

  testWidgets('trySend macet → dialog tampil sesudah 5 detik, "Keluar saja" '
      'tetap bisa', (tester) async {
    when(() => perubahan.trySend()).thenAnswer((_) => Completer<void>().future);
    when(() => perubahan.hasAny()).thenAnswer((_) async => true);
    await pasang(tester);
    await tester.tap(find.text('keluar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 4900));
    expect(find.text(l10n.logoutPendingTitle), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text(l10n.logoutPendingTitle), findsOneWidget);
    await tester.tap(find.text(l10n.logoutPendingLeave));
    await tester.pumpAndSettle();
    expect(hasil, isTrue);
  });

  testWidgets(
    'T25.8 · V14: "Coba kirim lagi" → flush ulang; antrean kosong → lanjut TANPA dialog kedua',
    (tester) async {
      var cek = 0;
      when(
        () => perubahan.hasAny(),
      ).thenAnswer((_) async => ++cek == 1); // berisi, lalu kosong
      await picu(tester);
      expect(find.text(l10n.logoutPendingTitle), findsOneWidget);
      await tester.tap(find.text(l10n.logoutPendingRetry));
      await tester.pumpAndSettle();
      expect(hasil, isTrue);
      expect(find.text(l10n.logoutPendingTitle), findsNothing);
      verify(() => perubahan.trySend()).called(2);
    },
  );

  test('T25.5 · Halaman Saya keluar lewat mintaKeluar; hapus akun tidak '
      'memeriksa antrean', () {
    final saya = File(
      'lib/features/profile/presentation/pages/saya_page.dart',
    ).readAsStringSync();
    expect(saya, contains('mintaKeluar('));
    final hapus = File(
      'lib/features/auth/presentation/widgets/delete_account_sheet.dart',
    ).readAsStringSync();
    expect(hapus, isNot(contains('confirmLogoutWithPendingSync')));
    expect(hapus, isNot(contains('mintaKeluar')));
  });

  group('mintaKeluar', () {
    late _Auth auth;

    Future<void> minta(WidgetTester tester) async {
      auth = _Auth();
      whenListen(
        auth,
        const Stream<AuthState>.empty(),
        initialState: const AuthInitial(),
      );
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: splitTestApp(
            l10n: l10n,
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () => mintaKeluar(c, changes: perubahan),
                child: const Text('keluar'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('keluar'));
      await tester.pumpAndSettle();
    }

    testWidgets('"Tunggu dulu" → SignOutRequested tidak dikirim', (
      tester,
    ) async {
      when(() => perubahan.hasAny()).thenAnswer((_) async => true);
      await minta(tester);
      await tester.tap(find.text(l10n.logoutPendingWait));
      await tester.pumpAndSettle();
      verifyNever(() => auth.add(const SignOutRequested()));
    });

    testWidgets('antrean kosong → SignOutRequested sekali', (tester) async {
      when(() => perubahan.hasAny()).thenAnswer((_) async => false);
      await minta(tester);
      verify(() => auth.add(const SignOutRequested())).called(1);
    });
  });

  testWidgets(
    'T25.9 · flush tertahan → indikator tampil, ketukan ulang tak flush kedua, '
    'back tak menutup; selesai → indikator hilang, rute bawah tetap',
    (tester) async {
      final tahan = Completer<void>();
      when(() => perubahan.trySend()).thenAnswer((_) => tahan.future);
      when(() => perubahan.hasAny()).thenAnswer((_) async => false);
      await pasang(tester);
      await tester.tap(find.text('keluar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Ketukan kedua pada pemicu: terhalang barrier modal.
      await tester.tap(find.text('keluar'), warnIfMissed: false);
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      verify(() => perubahan.trySend()).called(1);
      // Ketukan luar (barrier) tidak menutup indikator.
      await tester.tapAt(const Offset(2, 2));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Tombol kembali tidak menutup indikator.
      await tester.binding.handlePopRoute();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(hasil, isNull);

      tahan.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('keluar'), findsOneWidget); // rute di bawah masih ada
      expect(hasil, isTrue);
    },
  );

  testWidgets(
    'T25.10a · trySend melempar galat apa pun → ditelan, antrean tetap diperiksa',
    (tester) async {
      when(
        () => perubahan.trySend(),
      ).thenAnswer((_) async => throw StateError('x'));
      when(() => perubahan.hasAny()).thenAnswer((_) async => false);
      await picu(tester);
      expect(hasil, isTrue);
      verify(() => perubahan.hasAny()).called(1);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'T25.10b · hasAny melempar galat → dianggap masih ada: dialog tampil, ada jalan keluar',
    (tester) async {
      when(
        () => perubahan.hasAny(),
      ).thenAnswer((_) async => throw StateError('x'));
      await picu(tester);
      expect(find.text(l10n.logoutPendingTitle), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text(l10n.logoutPendingLeave));
      await tester.pumpAndSettle();
      expect(hasil, isTrue);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'T25.11 · ${dark ? "gelap" : "terang"}: kontras label tombol ≥ 4,5; 320x568 skala 2,0 tanpa overflow, tombol bisa diketuk',
      (tester) async {
        when(() => perubahan.hasAny()).thenAnswer((_) async => true);
        layarSempit(tester, tinggi: 568);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await picu(tester, dark: dark);
        expect(tester.takeException(), isNull);

        final latarDialog = tester
            .widget<Material>(
              find
                  .descendant(
                    of: find.byType(AlertDialog),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color!;
        Color warnaLabel(String t) =>
            tester.widget<Text>(find.text(t)).style!.color!;

        final kontrasCoba = rasioKontras(
          warnaLabel(l10n.logoutPendingRetry),
          AppColors.primary,
        );
        // ignore: avoid_print
        print('kontras putih/primary = ${kontrasCoba.toStringAsFixed(2)}');
        expect(warnaLabel(l10n.logoutPendingRetry), Colors.white);
        expect(kontrasCoba, greaterThanOrEqualTo(4.5));
        for (final t in [l10n.logoutPendingWait, l10n.logoutPendingLeave]) {
          expect(
            rasioKontras(warnaLabel(t), latarDialog),
            greaterThanOrEqualTo(4.5),
            reason: t,
          );
        }

        for (final t in [
          l10n.logoutPendingRetry,
          l10n.logoutPendingWait,
          l10n.logoutPendingLeave,
        ]) {
          final tombol = find.ancestor(
            of: find.text(t),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          );
          expect(tombol, findsOneWidget, reason: t);
          await tester.ensureVisible(tombol);
          await tester.pump();
          expect(tester.getSize(tombol).height, greaterThanOrEqualTo(48));
        }
        await tester.tap(find.text(l10n.logoutPendingWait));
        await tester.pumpAndSettle();
        expect(hasil, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
