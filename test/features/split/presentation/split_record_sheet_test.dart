import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_record_sheet.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';

import 'split_test_app.dart';

CategoryEntity _cat(String slug, int order) => CategoryEntity(
  id: order,
  slug: slug,
  labelKey: 'category_$slug',
  isBuiltIn: true,
  isLimitable: true,
  type: 'expense',
  sortOrder: order,
);

CategoryEntity _kustom(String slug, int order) => CategoryEntity(
  id: order,
  slug: slug,
  labelOverride: 'Kategori kustom nomor $order',
  isBuiltIn: false,
  isLimitable: true,
  type: 'expense',
  sortOrder: order,
);

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
  });

  testWidgets(
    'T22.8 · sheet Catat bagianku: tanggal read-only + keterangan; default terpilih; Catat → kategori',
    (tester) async {
      String? hasil;
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => hasil = await showSplitRecordSheet(
                c,
                categories: [_cat('food', 0), _cat('transport', 1)],
                initialCategory: 'food',
                dayKey: 20260924,
                amount: 34966,
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.splitRecordDateNote), findsOneWidget);
      expect(
        find.text('Kamis, 24 Sep 2026'),
        findsOneWidget,
      ); // P14 — hari asli intl
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, l10n.categoryFood),
            )
            .selected,
        isTrue,
      );
      await tester.tap(find.text(l10n.categoryTransport));
      await tester.pump();
      await tester.tap(find.text(l10n.splitRecordSave));
      await tester.pumpAndSettle();
      expect(hasil, 'transport');
    },
  );

  testWidgets(
    'T22.12 · layar 320x568 + skala teks 2,0 + 15 kategori → tanpa overflow; tombol simpan terjangkau dengan menggulir',
    (tester) async {
      layarSempit(tester, tinggi: 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      String? hasil;
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => hasil = await showSplitRecordSheet(
                c,
                categories: [
                  _cat('food', 0),
                  // Kategori kustom berlabel panjang, 14 buah → total 15.
                  for (var i = 1; i < 15; i++) _kustom('k$i', i),
                ],
                initialCategory: 'food',
                dayKey: 20260924,
                amount: 34966,
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final simpan = find.text(l10n.splitRecordSave);
      await tester.ensureVisible(simpan);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(simpan);
      await tester.pumpAndSettle();
      expect(hasil, 'food');
    },
  );

  for (final gelap in [false, true]) {
    testWidgets(
      'T22.13 · label chip terpilih & tak terpilih kontras >= 4,5:1 di latar sheet (${gelap ? 'gelap' : 'terang'})',
      (tester) async {
        await tester.pumpWidget(
          splitTestApp(
            l10n: l10n,
            dark: gelap,
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () => showSplitRecordSheet(
                  c,
                  categories: [_cat('food', 0), _cat('transport', 1)],
                  initialCategory: 'food',
                  dayKey: 20260924,
                  amount: 34966,
                ),
                child: const Text('buka'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('buka'));
        await tester.pumpAndSettle();
        final surface = gelap ? AppColors.bgDark : AppColors.bgLight;
        for (final label in [l10n.categoryFood, l10n.categoryTransport]) {
          final chip = find.widgetWithText(ChoiceChip, label);
          // Latar chip dilukis Ink di dalam Material → baca dari properti.
          final w = tester.widget<ChoiceChip>(chip);
          final latar = w.selected ? w.selectedColor : w.backgroundColor;
          final dasar = Color.alphaBlend(latar ?? Colors.transparent, surface);
          final para = tester.renderObject<RenderParagraph>(
            find.descendant(of: chip, matching: find.text(label)),
          );
          final warna = para.text.style!.color!;
          expect(
            rasioKontras(Color.alphaBlend(warna, dasar), dasar),
            greaterThanOrEqualTo(4.5),
            reason: '$label (${gelap ? 'gelap' : 'terang'})',
          );
        }
      },
    );
  }

  for (final gelap in [false, true]) {
    testWidgets(
      'U6 · sheet Catat (${gelap ? 'gelap' : 'terang'}): latar bg*, nominal tampil, chip terpilih hijau berteks putih, garis chip lain ≥ 3:1',
      (tester) async {
        await tester.pumpWidget(
          splitTestApp(
            l10n: l10n,
            dark: gelap,
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () => showSplitRecordSheet(
                  c,
                  categories: [_cat('food', 0), _cat('transport', 1)],
                  initialCategory: 'food',
                  dayKey: 20260924,
                  amount: 34966,
                ),
                child: const Text('buka'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('buka'));
        await tester.pumpAndSettle();
        final bg = gelap ? AppColors.bgDark : AppColors.bgLight;
        expect(find.text('Rp 34.966'), findsOneWidget);
        final sheet = tester
            .widgetList<Container>(
              find.descendant(
                of: find.byType(SplitRecordSheet),
                matching: find.byType(Container),
              ),
            )
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .first;
        expect(sheet.color, bg);
        Material chip(String label) => tester.widget<Material>(
          find
              .descendant(
                of: find.widgetWithText(ChoiceChip, label),
                matching: find.byType(Material),
              )
              .first,
        );
        // Latar chip dilukis Ink di dalam Material; baca dari properti chip.
        final pilih = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, l10n.categoryFood),
        );
        expect(pilih.selectedColor, AppColors.primary);
        expect(
          tester
              .renderObject<RenderParagraph>(find.text(l10n.categoryFood))
              .text
              .style!
              .color,
          Colors.white,
        );
        final lain = chip(l10n.categoryTransport).shape! as OutlinedBorder;
        expect(rasioKontras(lain.side.color, bg), greaterThanOrEqualTo(3));
      },
    );
  }
}
