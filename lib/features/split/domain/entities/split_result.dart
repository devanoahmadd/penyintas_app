import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_name_issue.dart';

/// Keluaran `SplitCalculator.compute`. [shares] & [myShare] hanya bermakna
/// bila [isValid] (P12) — draft tak sah → `shares` kosong, `myShare` 0.
class SplitResult extends Equatable {
  const SplitResult({
    required this.grandTotal,
    required this.shares,
    required this.myShare,
    required this.unassignedItemIds,
    required this.invalidReasons,
    this.helperTotal,
    this.subtotal = 0,
    this.nameIssues = const [],
    this.sharersWithoutItem = const [],
  });

  /// Total efektif (≥ 0). Per item: `totalOverride ?? hitungBantu`; Rata: total.
  final int grandTotal;

  /// Kunci = TEPAT himpunan penanggung; pembayar yang tak menanggung tak ada.
  final Map<String, int> shares;
  final int myShare;
  final Set<String> unassignedItemIds;

  /// Terurut prioritas R6.
  final List<SplitInvalidReason> invalidReasons;

  /// Per item: hasil `hitungBantu` — isi otomatis "Total di struk". Rata: null.
  final int? helperTotal;
  final int subtotal;
  final List<SplitNameIssue> nameIssues;

  /// L1 — id penanggung tanpa item (urutan peserta); aksi cepat di editor.
  final List<String> sharersWithoutItem;

  bool get isValid => invalidReasons.isEmpty;

  @override
  List<Object?> get props => [
    grandTotal,
    shares,
    myShare,
    unassignedItemIds,
    invalidReasons,
    helperTotal,
    subtotal,
    nameIssues,
    sharersWithoutItem,
  ];
}
