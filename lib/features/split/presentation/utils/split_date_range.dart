import 'package:flutter/material.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/utils/date_helper.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

/// Rentang picker tanggal split.
class SplitDateRange {
  const SplitDateRange({
    required this.first,
    required this.last,
    required this.initial,
  });
  final DateTime first;
  final DateTime last;
  final DateTime initial;
}

/// S-C1. Rentang 365 hari = AddTransaction (E12 benar-benar setara backdate).
/// E24: split > 365 hari lalu tetap bisa dibuka (first = tanggal split).
/// Review Focus #1: split "di depan" hari ini device (restore dari zona lebih
/// timur / jam dimundurkan) tak boleh membuat `showDatePicker` assert.
SplitDateRange splitDateRange({
  required int currentDayKey,
  required int todayKey,
}) {
  final kini = localMidnightOf(todayKey);
  final split = localMidnightOf(currentDayKey);
  // Hari KALENDER (konstruktor menormalkan sendiri), bukan Duration 24 jam.
  final batas = DateTime(kini.year, kini.month, kini.day - kSplitBackdateDays);
  return SplitDateRange(
    first: split.isBefore(batas) ? split : batas,
    last: split.isAfter(kini) ? split : kini,
    initial: split,
  );
}

/// Picker bergaya AddTransaction (`_DateField`). Hanya tanggal — jam milik
/// transaksi tertaut ditentukan `splitTxDate` (P4), bukan di sini.
Future<int?> pickSplitDate(
  BuildContext context, {
  required int currentDayKey,
  required int todayKey,
}) async {
  final r = splitDateRange(currentDayKey: currentDayKey, todayKey: todayKey);
  final dipilih = await showDatePicker(
    context: context,
    initialDate: r.initial,
    firstDate: r.first,
    lastDate: r.last,
    builder: (ctx, child) => Theme(
      data: Theme.of(ctx).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Theme.of(ctx).brightness,
        ),
      ),
      child: child!,
    ),
  );
  return dipilih == null ? null : localDayKey(dipilih);
}
