import 'package:equatable/equatable.dart';

/// Ringkasan section Riwayat (§8.1, S-D6) — dari kolom denormalisasi saja.
class SplitMonthlySummary extends Equatable {
  const SplitMonthlySummary({
    required this.monthKey,
    required this.count,
    required this.myShareSum,
    required this.coveredSum,
    required this.unrecordedSum,
  });

  /// `yyyymm` — bulan KALENDER dari `dayKey`, bukan siklus budget.
  final int monthKey;
  final int count;

  /// "bagianmu" — semua split, tercatat maupun belum (bukan "pengeluaranmu").
  final int myShareSum;

  /// "kamu talangi" — Σ (total − myShare) split yang Aku bayar.
  final int coveredSum;

  /// "belum dicatat" — hanya split yang MEMANG bisa dicatat (R2).
  final int unrecordedSum;

  @override
  List<Object?> get props => [
    monthKey,
    count,
    myShareSum,
    coveredSum,
    unrecordedSum,
  ];
}
