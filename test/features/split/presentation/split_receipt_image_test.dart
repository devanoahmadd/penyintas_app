import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_dashed_divider.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_receipt_image.dart';

import 'split_test_app.dart';

SplitShareContent _isi({
  required SplitMode mode,
  required int orang,
  int panjangNama = 30,
  String? items,
}) {
  final nama = List.generate(
    orang,
    (i) => '${'N' * (panjangNama - 2)}${i.toString().padLeft(2, '0')}',
  );
  return SplitShareContent(
    title: 'J' * 60,
    date: 'KAMIS, 24 SEP 2026',
    mode: mode,
    people: [
      for (var i = 0; i < orang; i++)
        SplitShareLine(
          name: nama[i],
          amount: 'Rp 50.000.000',
          isPayer: i == orang - 1,
          items: items,
        ),
    ],
    totalLine: mode == SplitMode.equal
        ? 'Total Rp 1.000.000.000 dibagi $orang orang'
        : 'Total Rp 1.000.000.000',
    sharerCount: orang,
    perPersonLine: mode == SplitMode.equal ? 'Per orang Rp 50.000.000' : null,
    namesLine: mode == SplitMode.equal ? nama.join(', ') : null,
    feesLine:
        'Termasuk PPN 11%, service 5%, dan diskon Rp 10.000.000, dibagi sesuai pesanan.',
    paidByLine: 'Dibayar dulu oleh ${nama.first}.',
  );
}

/// Menu terpanjang: 3 item × 40 grapheme + "(1/20)".
final _menuPanjang = List.generate(3, (_) => '${'m' * 40} (1/20)').join(', ');

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
  });

  Future<Size> pasang(
    WidgetTester tester,
    SplitShareContent c, {
    bool dark = false,
  }) async {
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        dark: dark,
        home: SingleChildScrollView(
          child: Align(
            alignment: Alignment.topLeft,
            child: SplitReceiptImage(
              content: c,
              strings: L10nSplitShareStrings(l10n),
              wordmark: l10n.appName,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    return tester.getSize(find.byType(SplitReceiptImage));
  }

  test(
    'T28.1 · tingkat: Rata selalu minimal; Per item 8→full, 9→compact, 14→compact, 15→minimal',
    () {
      SplitReceiptTier t(SplitMode m, int n) =>
          splitReceiptTierFor(_isi(mode: m, orang: n));
      expect(t(SplitMode.equal, 2), SplitReceiptTier.minimal);
      expect(t(SplitMode.itemized, 8), SplitReceiptTier.full);
      expect(t(SplitMode.itemized, 9), SplitReceiptTier.compact);
      expect(t(SplitMode.itemized, 14), SplitReceiptTier.compact);
      expect(t(SplitMode.itemized, 15), SplitReceiptTier.minimal);
    },
  );

  test(
    'T28.2 · tag pembayar dari splitSharePaidTag: ID "YANG BAYAR", EN "PAID"',
    () async {
      expect(splitPaidTagUpper(l10n.splitSharePaidTag), 'YANG BAYAR');
      expect(
        splitPaidTagUpper((await muatL10n('en')).splitSharePaidTag),
        'PAID',
      );
    },
  );

  testWidgets(
    'T28.3 · R6: isi dari SplitShareContent — eyebrow, judul, nominal, tag, biaya, dibayar oleh',
    (tester) async {
      final c = _isi(
        mode: SplitMode.itemized,
        orang: 3,
        panjangNama: 6,
        items: 'es teh (1/3)',
      );
      await pasang(tester, c);
      expect(find.text('KAMIS, 24 SEP 2026'), findsOneWidget);
      expect(find.text(c.title), findsOneWidget);
      expect(find.text('Rp 50.000.000'), findsNWidgets(3));
      expect(find.text('YANG BAYAR'), findsOneWidget);
      expect(find.text(c.feesLine!), findsOneWidget);
      expect(find.text(c.paidByLine!), findsOneWidget);
      expect(find.text(l10n.appName), findsOneWidget);
    },
  );

  testWidgets(
    'T28.4 · menu: full maks 2 baris, compact 1 baris, minimal tak digambar',
    (tester) async {
      await pasang(
        tester,
        _isi(mode: SplitMode.itemized, orang: 8, items: _menuPanjang),
      );
      expect(tester.widget<Text>(find.text(_menuPanjang).first).maxLines, 2);
      await pasang(
        tester,
        _isi(mode: SplitMode.itemized, orang: 9, items: _menuPanjang),
      );
      expect(tester.widget<Text>(find.text(_menuPanjang).first).maxLines, 1);
      await pasang(
        tester,
        _isi(mode: SplitMode.itemized, orang: 15, items: _menuPanjang),
      );
      expect(find.text(_menuPanjang), findsNothing);
    },
  );

  for (final (label, mode, n) in [
    ('T28.5 · full 8 orang', SplitMode.itemized, 8),
    ('T28.6 · compact 14 orang', SplitMode.itemized, 14),
    ('T28.7 · minimal 20 orang', SplitMode.itemized, 20),
    ('T28.8 · Rata 20 orang', SplitMode.equal, 20),
  ]) {
    testWidgets(
      '$label · nama 30 & menu terpanjang → lebar 360, tinggi ≤ 1000 (S-E2)',
      (tester) async {
        final ukuran = await pasang(
          tester,
          _isi(
            mode: mode,
            orang: n,
            items: mode == SplitMode.equal ? null : _menuPanjang,
          ),
        );
        expect(ukuran.width, kSplitReceiptWidth);
        expect(ukuran.height, lessThanOrEqualTo(kSplitReceiptMaxHeight));
      },
    );
  }

  testWidgets(
    'T28.9 · selalu terang: app gelap → latar tetap bgLight; tanpa BoxShadow',
    (tester) async {
      await pasang(
        tester,
        _isi(mode: SplitMode.itemized, orang: 3, panjangNama: 6),
        dark: true,
      );
      final kotak = tester.widgetList<Container>(
        find.descendant(
          of: find.byType(SplitReceiptImage),
          matching: find.byType(Container),
        ),
      );
      final dekor = kotak
          .map((k) => k.decoration)
          .whereType<BoxDecoration>()
          .toList();
      expect(dekor.first.color, AppColors.bgLight);
      expect(
        dekor.every((d) => d.boxShadow == null && d.gradient == null),
        isTrue,
      );
    },
  );

  testWidgets(
    'T28.10 · logo asli: SvgPicture.asset logo-m7, ≥ 24dp, tanpa colorFilter',
    (tester) async {
      await pasang(
        tester,
        _isi(mode: SplitMode.itemized, orang: 3, panjangNama: 6),
      );
      final logo = tester.widget<SvgPicture>(find.byType(SvgPicture));
      expect(
        (logo.bytesLoader as SvgAssetLoader).assetName,
        'assets/images/logo-m7.svg',
      );
      expect(logo.colorFilter, isNull);
      expect(
        tester.getSize(find.byType(SvgPicture)).shortestSide,
        greaterThanOrEqualTo(24),
      );
    },
  );

  test('T28.11 · tak ada literal copy di widget PNG (hanya path aset)', () {
    final src =
        File(
          'lib/features/split/presentation/widgets/split_receipt_image.dart',
        ).readAsLinesSync().where(
          (l) =>
              !l.trimLeft().startsWith('import ') &&
              !l.trimLeft().startsWith('//'),
        );
    final literal = RegExp(
      r"'[^']*'",
    ).allMatches(src.join('\n')).map((m) => m.group(0)).toSet();
    expect(literal, {"'assets/images/logo-m7.svg'"});
  });

  List<Text> semuaTeks(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byType(SplitReceiptImage),
          matching: find.byType(Text),
        ),
      )
      .toList();

  testWidgets(
    'T28.12 · pilihan C: garis mutedLight, nominal w600, menu & daftar nama mutedLight, kontras >= 4,5',
    (tester) async {
      // Per item (3 orang, ada menu): garis, nominal, menu.
      await pasang(
        tester,
        _isi(
          mode: SplitMode.itemized,
          orang: 3,
          panjangNama: 6,
          items: 'es teh (1/3)',
        ),
      );
      final garis = tester
          .widgetList<SplitDashedDivider>(find.byType(SplitDashedDivider))
          .toList();
      expect(garis, isNotEmpty);
      expect(garis.every((g) => g.color == AppColors.mutedLight), isTrue);
      for (final t in tester.widgetList<Text>(find.text('Rp 50.000.000'))) {
        expect(t.style!.fontWeight, FontWeight.w600);
      }
      for (final t in tester.widgetList<Text>(find.text('es teh (1/3)'))) {
        expect(t.style!.color, AppColors.mutedLight);
      }
      for (final t in semuaTeks(tester)) {
        expect(
          rasioKontras(t.style!.color!, AppColors.bgLight),
          greaterThanOrEqualTo(4.5),
          reason: t.data,
        );
      }

      // Rata: garis, baris pengecualian (nominal w600), daftar nama.
      final c = _isi(mode: SplitMode.equal, orang: 3, panjangNama: 6);
      await pasang(tester, c);
      final garisRata = tester
          .widgetList<SplitDashedDivider>(find.byType(SplitDashedDivider))
          .toList();
      expect(garisRata.every((g) => g.color == AppColors.mutedLight), isTrue);
      expect(tester.widgetList<Text>(find.text('Rp 50.000.000')), isNotEmpty);
      for (final t in tester.widgetList<Text>(find.text('Rp 50.000.000'))) {
        expect(t.style!.fontWeight, FontWeight.w600);
      }
      expect(
        tester.widget<Text>(find.text(c.namesLine!)).style!.color,
        AppColors.mutedLight,
      );
      for (final t in semuaTeks(tester)) {
        expect(
          rasioKontras(t.style!.color!, AppColors.bgLight),
          greaterThanOrEqualTo(4.5),
          reason: t.data,
        );
      }
    },
  );

  testWidgets(
    'T28.13 · nominal tak terpotong: baris terburuk tanpa overflow; total & per orang panjang utuh',
    (tester) async {
      // Nama 30 + pembayar (bertag) + Rp 50.000.000, semua tingkat.
      for (final (mode, n) in [
        (SplitMode.itemized, 3),
        (SplitMode.itemized, 12),
        (SplitMode.itemized, 20),
        (SplitMode.equal, 3),
      ]) {
        await pasang(
          tester,
          _isi(
            mode: mode,
            orang: n,
            items: mode == SplitMode.equal ? null : _menuPanjang,
          ),
        );
        for (final t in tester.widgetList<Text>(find.text('Rp 50.000.000'))) {
          expect(t.overflow, isNot(TextOverflow.ellipsis));
          expect(t.maxLines, isNull);
          expect(
            tester
                .renderObject<RenderParagraph>(find.byWidget(t))
                .didExceedMaxLines,
            isFalse,
          );
        }
        expect(find.text('YANG BAYAR'), findsOneWidget);
        // Nama (bukan nominal) yang mengalah: nominal tak lebih sempit dari teks alaminya.
        for (final e in find.text('Rp 50.000.000').evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          expect(
            p.size.width,
            greaterThanOrEqualTo(
              p.getMaxIntrinsicWidth(double.infinity) - 0.01,
            ),
          );
        }
      }
      // totalLine & perPersonLine panjang: tak ada paragraf yang terpotong diam-diam.
      for (final mode in [SplitMode.itemized, SplitMode.equal]) {
        await pasang(tester, _isi(mode: mode, orang: 3, panjangNama: 6));
        for (final r in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(SplitReceiptImage),
            matching: find.byType(RichText),
          ),
        )) {
          final teks = r.text.toPlainText();
          if (teks.startsWith('Total') || teks.startsWith('Per orang')) {
            expect(r.didExceedMaxLines, isFalse, reason: teks);
          }
        }
      }
    },
  );

  testWidgets(
    'T28.14 · tag pembayar sebaris dengan nama bila muat, di bawah nama bila tidak',
    (tester) async {
      SplitShareContent isi(String nama, String nominal) => SplitShareContent(
        title: 'Makan',
        date: 'KAMIS, 24 SEP 2026',
        mode: SplitMode.itemized,
        people: [SplitShareLine(name: nama, amount: nominal, isPayer: true)],
        totalLine: 'Total $nominal',
        sharerCount: 1,
      );
      double pusatY(WidgetTester t, Finder f) => t.getCenter(f).dy;

      // (a) nama pendek: tag di kanan nama, satu baris; nominal selaras.
      await pasang(tester, isi('Devano', 'Rp 33.200'));
      final nama = find.text('Devano');
      final tag = find.text('YANG BAYAR');
      final nominal = find.text('Rp 33.200').first;
      expect((pusatY(tester, tag) - pusatY(tester, nama)).abs(), lessThan(1));
      expect(
        tester.getTopLeft(tag).dx,
        greaterThan(tester.getTopRight(nama).dx),
      );
      double garisDasar(Finder f) {
        final r = tester.renderObject<RenderParagraph>(f);
        return r.localToGlobal(Offset.zero).dy +
            // ignore: invalid_use_of_protected_member
            r.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      }

      expect((garisDasar(nama) - garisDasar(nominal)).abs(), lessThan(1));

      // (b) nama 30 karakter: tag turun di bawah nama; tanpa overflow; nominal sebaris dengan nama.
      await pasang(tester, isi('N' * 30, 'Rp 50.000.000'));
      final nama2 = find.text('N' * 30);
      expect(
        tester.getTopLeft(find.text('YANG BAYAR')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(nama2).dy - 0.5),
      );
      final nominal2 = find.text('Rp 50.000.000').first;
      expect((garisDasar(nama2) - garisDasar(nominal2)).abs(), lessThan(1));
    },
  );

  testWidgets(
    'T28.15 · fontFamily varian cocok dengan weight-nya (berkas font tebal sungguhan)',
    (tester) async {
      // Varian dihitung dari google_fonts sendiri: copyWith(fontWeight) tak mengganti fontFamily.
      String varian(String keluarga, FontWeight w) => switch (keluarga
          .split('_')
          .first) {
        'PlusJakartaSans' => GoogleFonts.plusJakartaSans(
          fontWeight: w,
        ).fontFamily!,
        'InterTight' => GoogleFonts.interTight(fontWeight: w).fontFamily!,
        'JetBrainsMono' => GoogleFonts.jetBrainsMono(fontWeight: w).fontFamily!,
        _ => fail('keluarga tak dikenal: $keluarga'),
      };

      for (final c in [
        _isi(
          mode: SplitMode.itemized,
          orang: 3,
          panjangNama: 6,
          items: 'es teh (1/3)',
        ),
        _isi(mode: SplitMode.equal, orang: 3, panjangNama: 6),
      ]) {
        await pasang(tester, c);
        final teks = semuaTeks(tester);
        for (final t in teks) {
          final s = t.style!;
          expect(
            s.fontFamily,
            varian(s.fontFamily!, s.fontWeight ?? FontWeight.w400),
            reason: t.data,
          );
        }
        // Empat tempat yang dulu memakai copyWith(fontWeight).
        TextStyle gaya(String data) =>
            teks.firstWhere((t) => t.data == data).style!;
        expect(
          gaya(l10n.appName).fontFamily,
          GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700).fontFamily,
        );
        expect(
          gaya('Rp 50.000.000').fontFamily,
          GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w600).fontFamily,
        );
        expect(
          gaya(c.totalLine).fontFamily,
          c.mode == SplitMode.equal
              ? GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                ).fontFamily
              : GoogleFonts.jetBrainsMono(
                  fontWeight: FontWeight.w700,
                ).fontFamily,
        );
      }
    },
  );

  testWidgets(
    'T28.16 · struk tak bergantung gaya sekitar: tanpa Material = dengan Scaffold',
    (tester) async {
      final c = _isi(
        mode: SplitMode.itemized,
        orang: 3,
        panjangNama: 6,
        items: 'es teh (1/3)',
      );
      Widget struk() => Align(
        alignment: Alignment.topLeft,
        child: SplitReceiptImage(
          content: c,
          strings: L10nSplitShareStrings(l10n),
          wordmark: l10n.appName,
        ),
      );
      List<(String, TextDecoration?, double?, double?, Size)> efektif() => [
        for (final r in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(SplitReceiptImage),
            matching: find.byType(RichText),
          ),
        ))
          (
            r.text.toPlainText(),
            r.text.style?.decoration,
            r.text.style?.letterSpacing,
            r.text.style?.wordSpacing,
            r.size,
          ),
      ];

      await tester.pumpWidget(
        Directionality(textDirection: TextDirection.ltr, child: struk()),
      );
      await tester.pump();
      final polos = efektif();
      final ukuranPolos = tester.getSize(find.byType(SplitReceiptImage));
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Scaffold(body: struk()),
        ),
      );
      await tester.pump();
      final bertema = efektif();

      expect(polos, isNotEmpty);
      expect(bertema, polos);
      expect(tester.getSize(find.byType(SplitReceiptImage)), ukuranPolos);
      for (final e in polos) {
        expect(e.$2 ?? TextDecoration.none, TextDecoration.none, reason: e.$1);
      }
    },
  );
}
