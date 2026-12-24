import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/onboarding/presentation/pages/data_pending_page.dart';

/// Memakai berkas terjemahan ASLI: kunci yang hilang tampil sebagai nama
/// kuncinya dan langsung ketahuan di sini.
class _L10n extends LocalizationsDelegate<AppLocalizations> {
  const _L10n(this.bahasa);
  final String bahasa;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppLocalizations> load(Locale locale) async => AppLocalizations(
    Locale(bahasa),
    (jsonDecode(File('assets/translations/$bahasa.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((k, v) => MapEntry(k, v.toString())),
  );

  @override
  bool shouldReload(_L10n old) => false;
}

void main() {
  Future<void> pasang(
    WidgetTester t, {
    Future<void> Function()? onRetry,
    Future<void> Function(BuildContext)? onSignOut,
    String bahasa = 'id',
    double skala = 1,
    Brightness tema = Brightness.light,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: tema),
        localizationsDelegates: [
          _L10n(bahasa),
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(skala)),
          child: child!,
        ),
        home: DataPendingPage(
          onRetry: onRetry ?? () async {},
          onSignOut: onSignOut ?? (_) async {},
        ),
      ),
    );
    await t.pump();
  }

  const retry = Key('data_pending_retry');
  const keluar = Key('data_pending_sign_out');

  testWidgets('menampilkan judul, isi, dan dua tombol (id & en)', (t) async {
    await pasang(t);
    for (final teks in [
      'Data akunmu belum termuat',
      'Cek koneksimu, lalu coba lagi. Datamu aman.',
      'Coba lagi',
      'Keluar',
    ]) {
      expect(find.text(teks), findsOneWidget, reason: teks);
    }

    await t.pumpWidget(const SizedBox());
    await pasang(t, bahasa: 'en');
    for (final teks in [
      "Your account data hasn't loaded yet",
      'Check your connection, then try again. Your data is safe.',
      'Try again',
      'Log out',
    ]) {
      expect(find.text(teks), findsOneWidget, reason: teks);
    }
  });

  testWidgets('selama onRetry berjalan: tombol mati, ketukan kedua '
      'diabaikan', (t) async {
    final c = Completer<void>();
    var n = 0;
    await pasang(
      t,
      onRetry: () {
        n++;
        return c.future;
      },
    );

    // Dua ketukan di frame yang sama, sebelum tombol sempat digambar mati.
    await t.tap(find.byKey(retry));
    await t.tap(find.byKey(retry));
    await t.pump();
    await t.tap(find.byKey(retry), warnIfMissed: false);
    await t.pump();
    expect(n, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    c.complete();
    await t.pumpAndSettle();
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await t.tap(find.byKey(retry));
    expect(n, 2);
  });

  testWidgets('onRetry melempar → tombol hidup lagi', (t) async {
    var n = 0;
    await pasang(
      t,
      onRetry: () async {
        n++;
        throw Exception('gagal');
      },
    );
    await t.tap(find.byKey(retry));
    await t.pumpAndSettle();
    expect(find.text('Coba lagi'), findsOneWidget);
    await t.tap(find.byKey(retry));
    await t.pumpAndSettle();
    expect(n, 2);
  });

  testWidgets('layar dibuang selagi onRetry berjalan → tidak error', (t) async {
    final c = Completer<void>();
    await pasang(t, onRetry: () => c.future);
    await t.tap(find.byKey(retry));
    await t.pump();
    await t.pumpWidget(const SizedBox());
    c.complete();
    await t.pump();
    expect(t.takeException(), isNull);
  });

  for (final tema in Brightness.values) {
    testWidgets('teks 200% pada layar 320x568 tidak overflow, kedua tombol '
        'terjangkau (${tema.name})', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var keluarDipanggil = 0;
      await pasang(
        t,
        skala: 2,
        tema: tema,
        onSignOut: (_) async => keluarDipanggil++,
      );
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.byKey(keluar));
      await t.pumpAndSettle();
      await t.tap(find.byKey(keluar));
      expect(keluarDipanggil, 1);
    });
  }

  testWidgets('target sentuh kedua tombol minimal 48 dp', (t) async {
    await pasang(t);
    expect(t.getSize(find.byKey(retry)).height, greaterThanOrEqualTo(48));
    expect(t.getSize(find.byKey(keluar)).height, greaterThanOrEqualTo(48));
  });

  testWidgets('Keluar memanggil onSignOut sekali, juga selagi mencoba '
      'lagi', (t) async {
    final c = Completer<void>();
    var n = 0;
    await pasang(
      t,
      onRetry: () => Completer<void>().future,
      onSignOut: (_) {
        n++;
        return c.future;
      },
    );
    await t.tap(find.byKey(retry));
    await t.pump();
    await t.tap(find.byKey(keluar));
    await t.tap(find.byKey(keluar));
    await t.pump();
    expect(n, 1);
    c.complete();
    await t.pump();
  });
}
