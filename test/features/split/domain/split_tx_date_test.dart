import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/domain/services/split_tx_date.dart';

void main() {
  final kini = DateTime(2026, 9, 24, 19, 30, 45);

  test(
    'T10.4 · hari lampau: hari = dayKey, jam:menit = wallTime, detik dibuang',
    () {
      expect(
        splitTxDate(dayKey: 20260920, wallTime: kini, now: kini),
        DateTime(2026, 9, 20, 19, 30),
      );
      expect(
        splitTxDate(
          dayKey: 20260920,
          wallTime: DateTime(2026, 9, 1, 7, 5),
          now: kini,
        ),
        DateTime(2026, 9, 20, 7, 5),
      );
    },
  );

  test(
    'T10.5 · hari ini & jam melampaui now → dijepit ke now (hari TETAP)',
    () {
      expect(
        splitTxDate(
          dayKey: 20260924,
          wallTime: DateTime(2026, 9, 1, 22),
          now: kini,
        ),
        DateTime(2026, 9, 24, 19, 30),
      );
    },
  );

  test(
    'T10.6 · Review Focus #1: dayKey DI DEPAN hari ini device → hari dipertahankan (C3)',
    () {
      expect(
        splitTxDate(
          dayKey: 20260925,
          wallTime: DateTime(2026, 9, 1, 8),
          now: kini,
        ),
        DateTime(2026, 9, 25, 8),
      );
    },
  );
}
