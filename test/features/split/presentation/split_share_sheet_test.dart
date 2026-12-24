import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_share_sheet.dart';
import 'package:share_plus/share_plus.dart';

import '../split_test_fixtures.dart';
import 'split_test_app.dart';

void main() {
  late AppLocalizations l10n;
  late List<String> terkirim;
  late List<Rect?> asal;
  late List<SplitShareFormat> tercatat;
  String? clipboard;
  var salinan = 0;
  Object? galatShare;
  var galatSalin = false;
  Completer<void>? tahanShare;
  late ShareResultStatus status;

  setUpAll(initializeDateFormatting);

  setUp(() async {
    l10n = await muatL10n();
    terkirim = [];
    asal = [];
    tercatat = [];
    clipboard = null;
    salinan = 0;
    galatShare = null;
    galatSalin = false;
    tahanShare = null;
    status = ShareResultStatus.success;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            if (galatSalin) throw PlatformException(code: 'penuh');
            salinan++;
            clipboard = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
  });

  Future<void> buka(
    WidgetTester tester,
    SplitRecord r, {
    bool dark = false,
  }) async {
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        dark: dark,
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => showSplitShareSheet(
                c,
                record: r,
                shareText: (t, o) async {
                  terkirim.add(t);
                  asal.add(o);
                  if (galatShare != null) throw galatShare!;
                  await tahanShare?.future;
                  return ShareResult('uji', status);
                },
                onShared: tercatat.add,
              ),
              child: const Text('bagikan'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('bagikan'));
    await tester.pumpAndSettle();
  }

  /// Ketuk di zona berpenjaga: galat async yang lolos dikumpulkan ke [galat].
  /// `expect` sengaja DI LUAR zona — kegagalannya di dalam membuat test macet.
  Future<void> ketuk(
    WidgetTester tester,
    String teks,
    List<Object> galat, {
    bool settle = true,
  }) async {
    await runZonedGuarded(() async {
      await tester.tap(find.text(teks));
      settle ? await tester.pumpAndSettle() : await tester.pump();
    }, (e, _) => galat.add(e));
  }

  String teksFormatter(SplitRecord r) =>
      SplitShareFormatter.format(split: r, s: L10nSplitShareStrings(l10n));

  testWidgets(
    'T27.1 · Kirim teks → teks PERSIS keluaran formatter; sheet tertutup; onShared(text)',
    (tester) async {
      final r = splitPerItemContoh();
      await buka(tester, r);
      final galat = <Object>[];
      await runZonedGuarded(() async {
        await tester.tap(find.text(l10n.splitShareSendText));
        await tester.pumpAndSettle();
      }, (e, _) => galat.add(e));
      expect(terkirim, [teksFormatter(r)]);
      expect(find.text(l10n.splitShareSendText), findsNothing);
      expect(tercatat, [SplitShareFormat.text]);
    },
  );

  testWidgets(
    'T27.2 · Salin teks → clipboard = teks formatter + SnackBar "Teks disalin."; onShared(copy)',
    (tester) async {
      final r = splitPerItemContoh();
      await buka(tester, r);
      await tester.tap(find.text(l10n.splitShareCopy));
      await tester.pumpAndSettle();
      expect(clipboard, teksFormatter(r));
      expect(find.text(l10n.splitShareCopied), findsOneWidget);
      expect(tercatat, [SplitShareFormat.copy]);
    },
  );

  testWidgets('T27.3 · teks memakai locale aktif (EN → "(paid)")', (
    tester,
  ) async {
    l10n = await muatL10n('en');
    await buka(tester, splitPerItemContoh());
    await tester.tap(find.text(l10n.splitShareSendText));
    await tester.pumpAndSettle();
    expect(terkirim.single, contains('(paid)'));
  });

  testWidgets(
    'T27.7 · V24: share teks membawa asal (kotak tak kosong) — wajib di iPad',
    (tester) async {
      await buka(tester, splitPerItemContoh());
      final galat = <Object>[];
      await runZonedGuarded(() async {
        await tester.tap(find.text(l10n.splitShareSendText));
        await tester.pumpAndSettle();
      }, (e, _) => galat.add(e));
      expect(asal.single, isNotNull);
      expect(asal.single!.isEmpty, isFalse);
    },
  );

  testWidgets('T27.4 · tile ≥ 48dp', (tester) async {
    await buka(tester, splitPerItemContoh());
    expect(find.byType(ListTile), findsNWidgets(3));
    for (final t in tester.widgetList<ListTile>(find.byType(ListTile))) {
      expect(tester.getSize(find.byWidget(t)).height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets(
    'T27.8a · ketukan ganda cepat Kirim teks → satu kiriman, halaman di bawah sheet utuh',
    (tester) async {
      await buka(tester, splitPerItemContoh());
      // ModalRoute menolak pointer saat menutup; yang diuji penjaga kita sendiri:
      // dua onTap beruntun tanpa pump di antaranya.
      final tile = tester.widget<ListTile>(
        find.widgetWithText(ListTile, l10n.splitShareSendText),
      );
      tile.onTap!();
      tile.onTap!();
      await tester.pumpAndSettle();
      expect(terkirim, hasLength(1));
      expect(tercatat, [SplitShareFormat.text]);
      expect(find.text('bagikan'), findsOneWidget);
    },
  );

  testWidgets(
    'T27.8b · ketukan ganda cepat Salin teks → satu salinan, halaman di bawah sheet utuh',
    (tester) async {
      await buka(tester, splitPerItemContoh());
      // ModalRoute menolak pointer saat menutup; yang diuji penjaga kita sendiri:
      // dua onTap beruntun tanpa pump di antaranya.
      final tile = tester.widget<ListTile>(
        find.widgetWithText(ListTile, l10n.splitShareCopy),
      );
      tile.onTap!();
      tile.onTap!();
      await tester.pumpAndSettle();
      expect(salinan, 1);
      expect(tercatat, [SplitShareFormat.copy]);
      expect(find.text(l10n.splitShareCopied), findsOneWidget);
      expect(find.text('bagikan'), findsOneWidget);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'T27.9 · 320x568, skala teks 2,0, ${dark ? "gelap" : "terang"} → bisa digulir, tanpa overflow, judul text* ≥ 4,5:1 di bg*',
      (tester) async {
        layarSempit(tester, lebar: 320, tinggi: 568);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await buka(tester, splitPerItemContoh(), dark: dark);
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byType(SplitShareSheet),
            matching: find.byType(SingleChildScrollView),
          ),
          findsOneWidget,
        );
        final teks = dark ? AppColors.textDark : AppColors.textLight;
        final surface = dark ? AppColors.bgDark : AppColors.bgLight;
        for (final judul in [l10n.splitShareSendText, l10n.splitShareCopy]) {
          final warna = tester.widget<Text>(find.text(judul)).style?.color;
          expect(warna, teks, reason: judul);
          expect(
            rasioKontras(warna!, surface),
            greaterThanOrEqualTo(4.5),
            reason: judul,
          );
        }
      },
    );
  }

  testWidgets(
    'T27.10 · M5: shareText melempar → pesan di DALAM sheet (liveRegion); onShared tidak; tak naik ke zona; coba lagi berhasil',
    (tester) async {
      galatShare = StateError('gagal berbagi');
      await buka(tester, splitPerItemContoh());
      final galat = <Object>[];
      final pesan = find.descendant(
        of: find.byType(SplitShareSheet),
        matching: find.text(l10n.splitShareTextFailed),
      );
      await ketuk(tester, l10n.splitShareSendText, galat);
      expect(galat, isEmpty);
      expect(terkirim, hasLength(1)); // sempat dipanggil
      expect(tercatat, isEmpty);
      expect(pesan, findsOneWidget);
      expect(tester.getSemantics(pesan), isSemantics(isLiveRegion: true));

      // Coba lagi: pesan lama hilang selagi mengirim, lalu berhasil.
      galatShare = null;
      final tahan = tahanShare = Completer<void>();
      await ketuk(tester, l10n.splitShareSendText, galat, settle: false);
      expect(terkirim, hasLength(2));
      expect(pesan, findsNothing);
      tahan.complete();
      await tester.pumpAndSettle();
      expect(tercatat, [SplitShareFormat.text]);
      expect(find.byType(SplitShareSheet), findsNothing);
      expect(find.text('bagikan'), findsOneWidget);
      expect(galat, isEmpty);
    },
  );

  for (final gagal in [true, false]) {
    testWidgets(
      'M5 · sheet ditutup selagi mengirim lalu ${gagal ? "gagal" : "sukses"} → halaman di bawah tak ikut di-pop, tanpa galat',
      (tester) async {
        await buka(tester, splitPerItemContoh());
        // Tanpa zona berpenjaga: galat yang lolos langsung menggagalkan test.
        final tahan = tahanShare = Completer<void>();
        await tester.tap(find.text(l10n.splitShareSendText));
        await tester.pump();
        await tester.tapAt(const Offset(10, 10)); // barrier
        await tester.pump(); // animasi tutup baru mulai, State masih hidup
        gagal ? tahan.completeError(StateError('gagal')) : tahan.complete();
        await tester.pumpAndSettle();
        expect(find.byType(SplitShareSheet), findsNothing);
        expect(find.text('bagikan'), findsOneWidget);
        expect(tercatat, gagal ? isEmpty : [SplitShareFormat.text]);
      },
    );
  }

  testWidgets(
    'M5 · salin gagal → tanpa "Teks disalin.", tanpa pesan kirim, tak naik ke zona; salin lagi berhasil',
    (tester) async {
      galatSalin = true;
      await buka(tester, splitPerItemContoh());
      final galat = <Object>[];
      await ketuk(tester, l10n.splitShareCopy, galat);
      expect(galat, isEmpty);
      expect(find.text(l10n.splitShareCopied), findsNothing);
      expect(find.text(l10n.splitShareTextFailed), findsNothing);
      expect(tercatat, isEmpty);

      galatSalin = false;
      await ketuk(tester, l10n.splitShareCopy, galat);
      expect(find.text(l10n.splitShareCopied), findsOneWidget);
      expect(tercatat, [SplitShareFormat.copy]);
      expect(galat, isEmpty);
    },
  );

  testWidgets(
    'M5 · 320x568 skala 2,0: pesan gagal terlihat tanpa menggulir, tanpa overflow, kontras ≥ 4,5:1',
    (tester) async {
      layarSempit(tester, tinggi: 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      galatShare = StateError('gagal');
      await buka(tester, splitPerItemContoh());
      final galat = <Object>[];
      await ketuk(tester, l10n.splitShareSendText, galat);
      expect(galat, isEmpty);
      expect(tester.takeException(), isNull);
      final pesan = find.text(l10n.splitShareTextFailed);
      expect(tester.getRect(pesan).bottom, lessThanOrEqualTo(568));
      expect(pesan.hitTestable(), findsOneWidget);
      expect(
        rasioKontras(
          tester.widget<Text>(pesan).style!.color!,
          AppColors.bgLight,
        ),
        greaterThanOrEqualTo(4.5),
      );
    },
  );

  testWidgets(
    'M11 · berbagi teks dibatalkan → onShared tidak, tanpa pesan gagal, sheet tetap terbuka & bisa dipakai lagi',
    (tester) async {
      status = ShareResultStatus.dismissed;
      await buka(tester, splitPerItemContoh());
      await tester.tap(find.text(l10n.splitShareSendText));
      await tester.pumpAndSettle();
      expect(terkirim, hasLength(1));
      expect(tercatat, isEmpty);
      expect(find.text(l10n.splitShareTextFailed), findsNothing);
      expect(find.byType(SplitShareSheet), findsOneWidget);

      // `unavailable` = platform tak bisa memastikan → dihitung seperti sukses.
      status = ShareResultStatus.unavailable;
      await tester.tap(find.text(l10n.splitShareSendText));
      await tester.pumpAndSettle();
      expect(tercatat, [SplitShareFormat.text]);
      expect(find.byType(SplitShareSheet), findsNothing);
    },
  );

  testWidgets('T31.8 · Kirim teks sukses → onShared(text) TEPAT SEKALI', (
    tester,
  ) async {
    await buka(tester, splitPerItemContoh());
    await tester.tap(find.text(l10n.splitShareSendText));
    await tester.pumpAndSettle();
    expect(tercatat, [SplitShareFormat.text]);
  });

  for (final dark in [false, true]) {
    testWidgets('U6 · sheet Bagikan sewarna latar (dark=$dark)', (
      tester,
    ) async {
      await buka(tester, splitPerItemContoh(), dark: dark);
      expect(
        tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
        dark ? AppColors.bgDark : AppColors.bgLight,
      );
    });
  }
}
