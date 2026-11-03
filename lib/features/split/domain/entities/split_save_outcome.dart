import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';

/// Hasil `previewSave` / `commitSave` (§6.4, E8).
sealed class SplitSaveOutcome extends Equatable {
  const SplitSaveOutcome();
}

final class SplitSaveOk extends SplitSaveOutcome {
  const SplitSaveOk();

  @override
  List<Object?> get props => const [];
}

/// E8 — bagianku jadi 0 padahal sudah tercatat. [recordedAmount] = nominal
/// transaksi tertaut SAAT INI (dialog "Hapus catatan pengeluaran {nominal}?").
final class SplitSaveNeedsConfirm extends SplitSaveOutcome {
  const SplitSaveNeedsConfirm(this.recordedAmount);
  final int recordedAmount;

  @override
  List<Object?> get props => [recordedAmount];
}

final class SplitSaveInvalid extends SplitSaveOutcome {
  const SplitSaveInvalid(this.reasons);
  final List<SplitInvalidReason> reasons;

  @override
  List<Object?> get props => [reasons];
}
