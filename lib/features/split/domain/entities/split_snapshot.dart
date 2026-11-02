import 'package:equatable/equatable.dart';

/// Hasil hitung BEKU di payload (`result`, S-B6) — satu-satunya sumber angka
/// detail, teks share, PNG, ringkasan, dan transaksi tertaut.
class SplitSnapshot extends Equatable {
  const SplitSnapshot({
    required this.cv,
    required this.grandTotal,
    required this.shares,
    required this.meName,
  });

  /// `SplitCalculator.calculatorVersion` saat simpan.
  final int cv;
  final int grandTotal;
  final Map<String, int> shares;

  /// `displayName` ternormalisasi saat simpan; null → label `splitMe`.
  final String? meName;

  @override
  List<Object?> get props => [cv, grandTotal, shares, meName];
}
