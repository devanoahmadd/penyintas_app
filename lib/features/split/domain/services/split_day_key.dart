import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

/// V20 — `yyyymmdd` yang benar-benar tanggal kalender (round-trip lewat
/// `localMidnightOf`; 20260231 menormal ke 3 Maret → bukan) DAN dalam rentang
/// rules split. Dipakai writer (Task 10) & restore (Task 9 `fromFirestore`).
bool isValidSplitDayKey(int dayKey) =>
    dayKey >= kSplitDayKeyMin &&
    dayKey <= kSplitDayKeyMax &&
    localDayKey(localMidnightOf(dayKey)) == dayKey;
