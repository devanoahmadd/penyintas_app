import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';
import 'package:penyintas_app/features/split/presentation/pages/split_editor_page.dart';

import 'split_test_app.dart';

class _Editor extends MockBloc<SplitEditorEvent, SplitEditorState>
    implements SplitEditorBloc {}

SplitEditorState _st(int orang) {
  final s = SplitEditorState.awal().copyWith(
    status: SplitEditorStatus.editing,
    mode: SplitMode.equal,
    participants: [
      const SplitParticipant(id: 'p0', name: '', isMe: true, sharing: true),
      for (var i = 1; i < orang; i++)
        SplitParticipant(
          id: 'p$i',
          name: 'Teman $i',
          isMe: false,
          sharing: true,
        ),
    ],
    equalTotal: 900000,
    dayKey: 20260924,
    todayKey: 20260924,
  );
  return s.copyWith(result: SplitCalculator.compute(s.draft));
}

/// M6 — panel editor di layar pendek (lanskap, keyboard terbuka).
void main() {
  late AppLocalizations l10n;
  late _Editor bloc;

  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
    registerFallbackValue(const SplitSaveRequested());
  });
  setUp(() => bloc = _Editor());

  final panel = find.byKey(const ValueKey('split-share-panel'));

  /// Mengembalikan galat layout yang tertangkap.
  Future<List<String>> pasang(
    WidgetTester tester, {
    required double lebar,
    required double tinggi,
    required int orang,
    double keyboard = 0,
    double skala = 1,
    bool terbuka = false,
  }) async {
    layarSempit(tester, lebar: lebar, tinggi: tinggi);
    tester.platformDispatcher.textScaleFactorTestValue = skala;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    when(() => bloc.state).thenReturn(_st(orang));
    final galat = <String>[];
    final asli = FlutterError.onError;
    FlutterError.onError = (d) => galat.add(d.exceptionAsString());
    try {
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: BlocProvider<SplitEditorBloc>.value(
            value: bloc,
            child: SplitEditorPage(loadSuggestions: (_) async => const []),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (terbuka) {
        await tester.tap(
          find.descendant(of: panel, matching: find.text(l10n.splitYourShare)),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
      }
      if (keyboard > 0) {
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
        await tester.pumpAndSettle();
      }
    } finally {
      FlutterError.onError = asli;
    }
    return galat;
  }

  for (final (w, h) in [(640.0, 360.0), (568.0, 320.0)]) {
    for (final keyboard in [0.0, 200.0]) {
      for (final terbuka in [false, true]) {
        for (final orang in [2, 6, 20]) {
          for (final skala in [1.0, 2.0]) {
            testWidgets(
              'M6 · ${w}x$h keyboard $keyboard ${terbuka ? "terbuka" : "tertutup"} $orang orang skala $skala',
              (tester) async {
                final galat = await pasang(
                  tester,
                  lebar: w,
                  tinggi: h,
                  orang: orang,
                  keyboard: keyboard,
                  skala: skala,
                  terbuka: terbuka,
                );
                expect(galat, isEmpty);
                // Panel tak keluar layar/keyboard; formulir tetap kebagian.
                final batas = h - keyboard;
                expect(tester.getRect(panel).bottom, lessThanOrEqualTo(batas));
                expect(
                  tester.getSize(find.byType(ListView).first).height,
                  greaterThanOrEqualTo(32),
                );
                // "Lihat hasil" benar-benar bisa ditekan (bila perlu digulir).
                final tombol = find.text(l10n.splitSeeResult);
                // Menempel di bawah tanpa digulir, kecuali ruang di bawah
                // AppBar hanya 64dp (320 - 200 - 56).
                if (batas > 120) {
                  expect(tombol.hitTestable(), findsOneWidget);
                }
                await tester.ensureVisible(tombol);
                await tester.pumpAndSettle();
                await tester.tap(tombol);
                verify(() => bloc.add(const SplitSaveRequested())).called(1);
              },
            );
          }
        }
      }
    }
  }

  testWidgets(
    'M6 · layar pendek, terbuka, 20 orang: geser di ringkasan menggulir sampai orang terakhir',
    (tester) async {
      await pasang(tester, lebar: 640, tinggi: 360, orang: 20, terbuka: true);
      final terakhir = find.descendant(
        of: panel,
        matching: find.text('Teman 19'),
      );
      expect(terakhir.hitTestable(), findsNothing);
      for (var i = 0; i < 12; i++) {
        await tester.dragFrom(
          tester.getRect(panel).topCenter + const Offset(0, 40),
          const Offset(0, -100),
        );
        await tester.pumpAndSettle();
      }
      expect(terakhir.hitTestable(), findsOneWidget);
    },
  );

  // Angka diukur sebelum M6: potret biasa tak boleh bergeser.
  for (final (orang, terbuka, keyboard, atasPanel, atasTombol) in [
    (6, false, 0.0, 464.0, 591.0),
    (6, true, 0.0, 316.0, 591.0),
    (20, true, 0.0, 228.0, 591.0),
    (6, false, 280.0, 208.0, 311.0),
  ]) {
    testWidgets(
      'M6 · potret 360x640 tak berubah: $orang orang ${terbuka ? "terbuka" : "tertutup"} keyboard $keyboard',
      (tester) async {
        final galat = await pasang(
          tester,
          lebar: 360,
          tinggi: 640,
          orang: orang,
          terbuka: terbuka,
          keyboard: keyboard,
        );
        expect(galat, isEmpty);
        expect(tester.getRect(panel).top, atasPanel);
        expect(tester.getRect(find.text(l10n.splitSeeResult)).top, atasTombol);
      },
    );
  }
}
