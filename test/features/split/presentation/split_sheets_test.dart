import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_item_sheet.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_name_sheet.dart';

import 'split_test_app.dart';

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    initializeDateFormatting();
    l10n = await muatL10n();
  });

  testWidgets(
    'T20.4 · nama > 30 grapheme → "Terlalu panjang", tombol Tambah nonaktif',
    (tester) async {
      String? hasil = 'belum';
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => hasil = await showSplitNameSheet(
                c,
                suggestions: Future.value(const []),
                takenKeys: const {},
                selfKeys: const {'aku', 'me'},
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'a' * 31);
      await tester.pump();
      expect(find.text(l10n.splitTextTooLong), findsOneWidget);
      await tester.tap(find.text(l10n.splitAddConfirm));
      await tester.pumpAndSettle();
      expect(hasil, 'belum'); // tidak tertutup
    },
  );

  testWidgets(
    'T20.5 · N6: sama dengan namamu / sudah ada → pesan masing-masing; nama sah → kembali ter-trim',
    (tester) async {
      String? hasil;
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => hasil = await showSplitNameSheet(
                c,
                suggestions: Future.value(const []),
                takenKeys: const {'raka'},
                selfKeys: const {'aku', 'me', 'devano'},
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Devano');
      await tester.pump();
      expect(find.text(l10n.splitNameSameAsYou('Devano')), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'RAKA');
      await tester.pump();
      expect(find.text(l10n.splitNameDuplicate('RAKA')), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  Sinta  ');
      await tester.pump();
      await tester.tap(find.text(l10n.splitAddConfirm));
      await tester.pumpAndSettle();
      expect(hasil, 'Sinta');
    },
  );

  testWidgets(
    'T20.7 · saran nama (S-C6): chip tampil (kecuali yang sudah ada & nama diri, V21); tap → kembali nama itu',
    (tester) async {
      String? hasil;
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => hasil = await showSplitNameSheet(
                c,
                suggestions: Future.value(const ['Raka', 'Bima', 'Devano']),
                takenKeys: const {'raka'},
                selfKeys: const {'aku', 'me', 'devano'},
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.splitNameSuggestions), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'Raka'), findsNothing);
      expect(find.widgetWithText(ActionChip, 'Devano'), findsNothing); // V21
      await tester.tap(find.widgetWithText(ActionChip, 'Bima'));
      await tester.pumpAndSettle();
      expect(hasil, 'Bima');
    },
  );

  testWidgets(
    'T20.8 · item: nama > 40 & nominal 0 ditolak; sah → (nama, nominal); ubah → bisa Hapus',
    (tester) async {
      layarSempit(
        tester,
        lebar: 400,
        tinggi: 1000,
      ); // sheet + keypad muat tanpa gulir
      SplitItemSheetResult? hasil;
      SplitItem? awal;
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async =>
                  hasil = await showSplitItemSheet(c, initial: awal),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'b' * 41);
      await tester.pump();
      expect(find.text(l10n.splitTextTooLong), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'es teh');
      await tester.pump(); // bangun ulang agar tombol aktif sebelum ditekan
      await tester.tap(find.text(l10n.splitAddConfirm));
      await tester.pump();
      expect(
        find.text(l10n.splitItemAmountInvalid('Rp 1', 'Rp 100.000.000')),
        findsOneWidget,
      ); // nominal masih 0 (V25)
      for (final k in ['9', '000']) {
        await tester.tap(find.text(k));
      }
      await tester.tap(find.text(l10n.splitAddConfirm));
      await tester.pumpAndSettle();
      expect(
        [hasil!.name, hasil!.amount, hasil!.delete],
        ['es teh', 9000, false],
      );

      awal = const SplitItem(
        id: 'i0',
        name: 'es teh',
        amount: 9000,
        assignees: [],
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.splitItemDelete));
      await tester.pumpAndSettle();
      expect(hasil!.delete, isTrue);
    },
  );

  testWidgets(
    'T20.10 · V7: karakter terlarang (bidi, lebar-nol) dibuang saat ditempel; spasi dirapatkan saat kirim',
    (tester) async {
      String? hasil;
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => hasil = await showSplitNameSheet(
                c,
                suggestions: Future.value(const []),
                takenKeys: const {},
                selfKeys: const {'aku', 'me'},
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ra\u202Eka\u200B   K');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Raka   K',
      );
      await tester.tap(find.text(l10n.splitAddConfirm));
      await tester.pumpAndSettle();
      expect(hasil, 'Raka K');
    },
  );

  testWidgets('T20.9 · dark mode: latar sheet bgDark', (tester) async {
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        dark: true,
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => showSplitNameSheet(
              c,
              suggestions: Future.value(const []),
              takenKeys: const {},
              selfKeys: const {},
            ),
            child: const Text('buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    final kotak = tester.widgetList<Container>(
      find.descendant(
        of: find.byType(SplitNameSheet),
        matching: find.byType(Container),
      ),
    );
    expect(
      kotak.any(
        (k) => (k.decoration as BoxDecoration?)?.color == AppColors.bgDark,
      ),
      isTrue,
    );
  });

  testWidgets(
    'T20.11 · teks "Hapus item" kontras >= 4,5:1 di bgLight & bgDark',
    (tester) async {
      const awal = SplitItem(
        id: 'i0',
        name: 'es teh',
        amount: 9000,
        assignees: [],
      );
      Widget app({required bool dark}) => splitTestApp(
        l10n: l10n,
        dark: dark,
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => showSplitItemSheet(c, initial: awal),
            child: const Text('buka'),
          ),
        ),
      );
      await tester.pumpWidget(app(dark: false));
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      final terang = tester
          .widget<Text>(find.text(l10n.splitItemDelete))
          .style!
          .color!;
      expect(
        rasioKontras(terang, AppColors.bgLight),
        greaterThanOrEqualTo(4.5),
      );

      await tester.pumpWidget(app(dark: true));
      await tester
          .pumpAndSettle(); // tanpa ini warna terbaca di tengah animasi tema
      final gelap = tester
          .widget<Text>(find.text(l10n.splitItemDelete))
          .style!
          .color!;
      expect(rasioKontras(gelap, AppColors.bgDark), greaterThanOrEqualTo(4.5));
    },
  );

  testWidgets(
    'T20.12 · layar 320x568, skala teks 2,0, keyboard 260: sheet nama & item tanpa overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(() {
        tester.view.reset();
        tester.platformDispatcher.clearAllTestValues();
      });
      final saran = [
        for (var i = 0; i < 12; i++)
          '${'N' * 29}${String.fromCharCode(65 + i)}',
      ];
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => Column(
              children: [
                TextButton(
                  onPressed: () => showSplitNameSheet(
                    c,
                    suggestions: Future.value(saran),
                    takenKeys: const {},
                    selfKeys: const {},
                  ),
                  child: const Text('nama'),
                ),
                TextButton(
                  onPressed: () => showSplitItemSheet(
                    c,
                    initial: const SplitItem(
                      id: 'i0',
                      name: 'es teh',
                      amount: 9000,
                      assignees: [],
                    ),
                  ),
                  child: const Text('item'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('nama'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SplitNameSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(SplitNameSheet))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('item'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SplitItemSheet), findsOneWidget);
    },
  );

  testWidgets(
    'T20.13 · teks galat (nama, nama item, nominal) kontras >= 4,5:1 di bgLight & bgDark',
    (tester) async {
      Widget app({
        required bool dark,
        required Future<void> Function(BuildContext) buka,
      }) => splitTestApp(
        l10n: l10n,
        dark: dark,
        home: Builder(
          builder: (c) =>
              TextButton(onPressed: () => buka(c), child: const Text('buka')),
        ),
      );

      // Warna AKHIR yang dirender (RenderParagraph), bukan Text.style.
      Color warnaRender(String pesan) {
        final rp = tester.renderObject<RenderParagraph>(find.text(pesan));
        return rp.text.style!.color!;
      }

      Future<void> periksa({
        required Future<void> Function(BuildContext) buka,
        required Future<void> Function() siapkan,
        required String pesan,
      }) async {
        await tester.pumpWidget(app(dark: false, buka: buka));
        await tester.tap(find.text('buka'));
        await tester.pumpAndSettle();
        await siapkan();
        for (final dark in [false, true]) {
          await tester.pumpWidget(app(dark: dark, buka: buka));
          await tester
              .pumpAndSettle(); // tanpa ini warna terbaca di tengah animasi
          final latar = dark ? AppColors.bgDark : AppColors.bgLight;
          expect(
            rasioKontras(warnaRender(pesan), latar),
            greaterThanOrEqualTo(4.5),
            reason: '"$pesan" dark=$dark',
          );
        }
        Navigator.of(tester.element(find.text(pesan))).pop();
        await tester.pumpAndSettle();
      }

      Future<void> bukaNama(BuildContext c) async {
        await showSplitNameSheet(
          c,
          suggestions: Future.value(const []),
          takenKeys: const {'raka'},
          selfKeys: const {'aku', 'me'},
        );
      }

      Future<void> bukaItem(BuildContext c) async {
        await showSplitItemSheet(c);
      }

      await periksa(
        buka: bukaNama,
        siapkan: () async {
          await tester.enterText(find.byType(TextField), 'a' * 31);
          await tester.pump();
        },
        pesan: l10n.splitTextTooLong,
      );
      await periksa(
        buka: bukaNama,
        siapkan: () async {
          await tester.enterText(find.byType(TextField), 'RAKA');
          await tester.pump();
        },
        pesan: l10n.splitNameDuplicate('RAKA'),
      );
      await periksa(
        buka: bukaItem,
        siapkan: () async {
          await tester.enterText(find.byType(TextField), 'b' * 41);
          await tester.pump();
        },
        pesan: l10n.splitTextTooLong,
      );
      await periksa(
        buka: bukaItem,
        siapkan: () async {
          await tester.enterText(find.byType(TextField), 'es teh');
          await tester.pump();
          await tester.tap(find.text(l10n.splitAddConfirm));
          await tester.pump();
        },
        pesan: l10n.splitItemAmountInvalid('Rp 1', 'Rp 100.000.000'),
      );
    },
  );

  testWidgets('M7 · tombol sheet item: tambah = "Tambah", ubah = "Simpan"', (
    tester,
  ) async {
    layarSempit(tester, lebar: 400, tinggi: 1000);
    SplitItemSheetResult? hasil;
    SplitItem? awal;
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () async =>
                hasil = await showSplitItemSheet(c, initial: awal),
            child: const Text('buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.splitAddConfirm), findsOneWidget);
    expect(find.text(l10n.btnSave), findsNothing);
    Navigator.of(tester.element(find.byType(SplitItemSheet))).pop();
    await tester.pumpAndSettle();

    awal = const SplitItem(
      id: 'i0',
      name: 'es teh',
      amount: 9000,
      assignees: [],
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.splitAddConfirm), findsNothing);
    await tester.tap(find.text(l10n.btnSave));
    await tester.pumpAndSettle();
    expect(
      [hasil!.name, hasil!.amount, hasil!.delete],
      ['es teh', 9000, false],
    );
  });

  testWidgets(
    'U5 · sheet item: label Nama item + contoh "es teh 3x" + label Harga total terlihat sebelum mengetik; latar bgLight',
    (tester) async {
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => showSplitItemSheet(c),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.splitItemNameHint), findsOneWidget);
      final contoh = find.text(l10n.splitItemNameExample);
      expect(contoh, findsOneWidget);
      final redup = find.ancestor(
        of: contoh,
        matching: find.byType(AnimatedOpacity),
      );
      for (final o in tester.widgetList<AnimatedOpacity>(redup)) {
        expect(o.opacity, 1);
      }
      expect(find.text(l10n.splitItemAmountLabel), findsOneWidget);
      final kotak = tester.widget<InputDecorator>(find.byType(InputDecorator));
      expect(kotak.decoration.fillColor, AppColors.bgLight);
      final sheet = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(SplitItemSheet),
              matching: find.byType(Container),
            ),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .first;
      expect(sheet.color, AppColors.bgLight);
    },
  );

  group('#304 — sheet nama menolak nama yang hilang di teks bagikan', () {
    String? hasil;

    Future<void> buka(
      WidgetTester tester, {
      Set<String> teman = const {},
      List<String> saran = const [],
    }) async {
      hasil = 'belum';
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => hasil = await showSplitNameSheet(
                c,
                suggestions: Future.value(saran),
                takenKeys: teman,
                selfKeys: const {'aku', 'me'},
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }

    Future<void> ketik(WidgetTester tester, String nama) async {
      await tester.enterText(find.byType(TextField), nama);
      await tester.pump();
      await tester.tap(find.text(l10n.splitAddConfirm));
      await tester.pumpAndSettle();
    }

    testWidgets('N1 · hanya tanda format → ditolak dengan pesan', (
      tester,
    ) async {
      for (final nama in ['*', '~ _', '>']) {
        await buka(tester);
        await ketik(tester, nama);
        expect(find.text(l10n.splitNameNoText), findsOneWidget, reason: nama);
        expect(hasil, 'belum', reason: nama);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('N2 · kembar sesudah dibersihkan, dua arah', (tester) async {
      for (final (ada, baru) in [('raka', 'Raka*'), ('raka*', 'Raka')]) {
        await buka(tester, teman: {ada});
        await ketik(tester, baru);
        expect(
          find.text(l10n.splitNameDuplicate(baru)),
          findsOneWidget,
          reason: '$ada / $baru',
        );
        expect(hasil, 'belum');
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('N3 · "Aku*" tetap dikenali sebagai dirimu', (tester) async {
      await buka(tester);
      await ketik(tester, 'Aku*');
      expect(find.text(l10n.splitNameSameAsYou('Aku*')), findsOneWidget);
      expect(hasil, 'belum');
    });

    testWidgets('N4 · saran lama yang tak sah tak ditawarkan', (tester) async {
      await buka(tester, teman: {'raka'}, saran: ['*', 'Raka_', 'Sinta']);
      expect(find.widgetWithText(ActionChip, 'Sinta'), findsOneWidget);
      expect(find.byType(ActionChip), findsOneWidget);
    });

    testWidgets('N5 · nama berisi tanda di tengah tetap diterima apa adanya', (
      tester,
    ) async {
      await buka(tester);
      await ketik(tester, 'Dwi_A');
      expect(hasil, 'Dwi_A');
    });
  });
}
