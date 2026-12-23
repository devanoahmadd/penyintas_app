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
      'T22.13 · label chip terpilih & tak terpilih kontras >= 4,5:1 di surface (${gelap ? 'gelap' : 'terang'})',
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
                ),
                child: const Text('buka'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('buka'));
        await tester.pumpAndSettle();
        final surface = gelap ? AppColors.surfaceDark : AppColors.surfaceLight;
        for (final label in [l10n.categoryFood, l10n.categoryTransport]) {
          final chip = find.widgetWithText(ChoiceChip, label);
          // Latar chip dirender Material di dalam chip; komposit di atas surface.
          final latar = tester
              .widget<Material>(
                find
                    .descendant(of: chip, matching: find.byType(Material))
                    .first,
              )
              .color;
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
}
