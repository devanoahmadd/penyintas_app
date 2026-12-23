part of 'split_editor_bloc.dart';

sealed class SplitEditorEvent extends Equatable {
  const SplitEditorEvent();
  @override
  List<Object?> get props => const [];
}

final class SplitEditorOpened extends SplitEditorEvent {
  const SplitEditorOpened({this.splitId});

  /// null = split baru (UUID dibuat di handler, S-D1).
  final String? splitId;
  @override
  List<Object?> get props => [splitId];
}

final class SplitModeChanged extends SplitEditorEvent {
  const SplitModeChanged(this.mode);
  final SplitMode mode;
  @override
  List<Object?> get props => [mode];
}

final class SplitPersonAdded extends SplitEditorEvent {
  const SplitPersonAdded(this.name);
  final String name;
  @override
  List<Object?> get props => [name];
}

final class SplitPersonRemoved extends SplitEditorEvent {
  const SplitPersonRemoved(this.participantId);
  final String participantId;
  @override
  List<Object?> get props => [participantId];
}

final class SplitMeSharingToggled extends SplitEditorEvent {
  const SplitMeSharingToggled();
}

final class SplitPayerChanged extends SplitEditorEvent {
  const SplitPayerChanged(this.participantId);
  final String participantId;
  @override
  List<Object?> get props => [participantId];
}

final class SplitEqualTotalChanged extends SplitEditorEvent {
  const SplitEqualTotalChanged(this.total);
  final int? total;
  @override
  List<Object?> get props => [total];
}

final class SplitItemAdded extends SplitEditorEvent {
  const SplitItemAdded(this.name, this.amount);
  final String name;
  final int amount;
  @override
  List<Object?> get props => [name, amount];
}

final class SplitItemUpdated extends SplitEditorEvent {
  const SplitItemUpdated(this.itemId, this.name, this.amount);
  final String itemId;
  final String name;
  final int amount;
  @override
  List<Object?> get props => [itemId, name, amount];
}

final class SplitItemRemoved extends SplitEditorEvent {
  const SplitItemRemoved(this.itemId);
  final String itemId;
  @override
  List<Object?> get props => [itemId];
}

final class SplitItemAssigneeToggled extends SplitEditorEvent {
  const SplitItemAssigneeToggled(this.itemId, this.participantId);
  final String itemId;
  final String participantId;
  @override
  List<Object?> get props => [itemId, participantId];
}

final class SplitTaxChanged extends SplitEditorEvent {
  const SplitTaxChanged(this.bp);
  final int bp;
  @override
  List<Object?> get props => [bp];
}

final class SplitServiceChanged extends SplitEditorEvent {
  const SplitServiceChanged(this.bp);
  final int bp;
  @override
  List<Object?> get props => [bp];
}

/// Teks PPN di layar tak sah (mis. "11,555"): bp TIDAK berubah, simpan terkunci.
final class SplitTaxInputRejected extends SplitEditorEvent {
  const SplitTaxInputRejected();
}

/// Teks Service di layar tak sah: bp TIDAK berubah, simpan terkunci.
final class SplitServiceInputRejected extends SplitEditorEvent {
  const SplitServiceInputRejected();
}

final class SplitDiscountChanged extends SplitEditorEvent {
  const SplitDiscountChanged(this.amount);
  final int amount;
  @override
  List<Object?> get props => [amount];
}

/// null = "Pakai hitungan otomatis".
final class SplitTotalOverrideChanged extends SplitEditorEvent {
  const SplitTotalOverrideChanged(this.total);
  final int? total;
  @override
  List<Object?> get props => [total];
}

final class SplitTitleChanged extends SplitEditorEvent {
  const SplitTitleChanged(this.title);
  final String title;
  @override
  List<Object?> get props => [title];
}

final class SplitDateChanged extends SplitEditorEvent {
  const SplitDateChanged(this.dayKey);
  final int dayKey;
  @override
  List<Object?> get props => [dayKey];
}

final class SplitSaveRequested extends SplitEditorEvent {
  const SplitSaveRequested();
}

/// E8 — "Hapus": izinkan menghapus transaksi tertaut karena bagianku 0.
final class SplitDeleteRecordConfirmed extends SplitEditorEvent {
  const SplitDeleteRecordConfirmed();
}

/// E8 — "Batal simpan".
final class SplitDeleteRecordCancelled extends SplitEditorEvent {
  const SplitDeleteRecordCancelled();
}
