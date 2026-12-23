import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_date_range.dart';

import 'split_test_app.dart';

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    initializeDateFormatting();
    l10n = await muatL10n();
  });

  test(
    'T20.1 · split hari ini → first = 365 hari kalender lalu, last = hari ini',
    () {
      final r = splitDateRange(currentDayKey: 20260924, todayKey: 20260924);
      expect(r.first, DateTime(2025, 9, 24));
      expect(r.last, DateTime(2026, 9, 24));
      expect(r.initial, DateTime(2026, 9, 24));
    },
  );

  test(
    'T20.2 · E24: split > 365 hari lalu → first = tanggal split (tanpa assert initialDate < firstDate)',
    () {
      final r = splitDateRange(currentDayKey: 20250101, todayKey: 20260924);
      expect(r.first, DateTime(2025, 1, 1));
      expect(r.last, DateTime(2026, 9, 24));
    },
  );

  test(
    'T20.3 · masa depan ditolak: last = hari ini untuk split hari ini/lampau',
    () {
      expect(
        splitDateRange(currentDayKey: 20260920, todayKey: 20260924).last,
        DateTime(2026, 9, 24),
      );
    },
  );

  testWidgets(
    'T20.6 · Review Focus #1: split DI DEPAN hari ini device → picker terbuka tanpa assert',
    (tester) async {
      final r = splitDateRange(currentDayKey: 20260925, todayKey: 20260924);
      expect(r.last, DateTime(2026, 9, 25));
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () =>
                  pickSplitDate(c, currentDayKey: 20260925, todayKey: 20260924),
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    },
  );
}
