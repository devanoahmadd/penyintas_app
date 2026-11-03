import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';

/// Permintaan simpan (§6.4 SaveSplit). [displayName] mentah dari profil;
/// writer yang menormalisasinya jadi `meName` (P3).
class SplitSaveRequest extends Equatable {
  const SplitSaveRequest({
    required this.id,
    required this.title,
    required this.dayKey,
    required this.draft,
    required this.displayName,
    this.deleteRecordIfZero = false,
  });

  /// UUID yang dibuat saat editor dibuka (S-D1).
  final String id;
  final String title;
  final int dayKey;
  final SplitDraft draft;
  final String? displayName;

  /// E8 — izin menghapus transaksi tertaut bila bagianku jadi 0.
  final bool deleteRecordIfZero;

  SplitSaveRequest copyWith({bool? deleteRecordIfZero}) => SplitSaveRequest(
    id: id,
    title: title,
    dayKey: dayKey,
    draft: draft,
    displayName: displayName,
    deleteRecordIfZero: deleteRecordIfZero ?? this.deleteRecordIfZero,
  );

  @override
  List<Object?> get props => [
    id,
    title,
    dayKey,
    draft,
    displayName,
    deleteRecordIfZero,
  ];
}
