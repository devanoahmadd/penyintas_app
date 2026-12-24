part of 'edit_transaction_bloc.dart';

sealed class EditTransactionState extends Equatable {
  const EditTransactionState();
}

final class EditTransactionInProgress extends EditTransactionState {
  const EditTransactionInProgress({
    required this.originalId,
    required this.originalCreatedAt,
    required this.amount,
    required this.originalAmount,
    required this.category,
    required this.type,
    required this.note,
    required this.date,
    required this.isFixed,
    required this.sourceBillId,
    required this.sourceSplitId,
    this.selectedGoalId,
  });

  final String originalId;
  final DateTime originalCreatedAt;
  final int amount;

  /// Nominal saat sheet dibuka.
  final int originalAmount;
  final String category;
  final TransactionType type;
  final String note;
  final DateTime date;
  final int? selectedGoalId;

  /// C1 — dibawa apa adanya dari entity awal, TIDAK pernah diturunkan ulang
  /// dari kategori dan TIDAK bisa diubah event apa pun. `isFixed` adalah
  /// pernyataan akuntansi ("sudah diwakili fixedExpenses di muka"), bukan
  /// label kategori; tidak ada UI untuk menyatakannya saat mengedit.
  final bool isFixed;

  /// C1 — link balik ke tagihan asal (undo K1/K2). Hilang dari state berarti
  /// hilang dari DB, karena updateTransaction menulis companion PENUH.
  final int? sourceBillId;

  /// A3 K3a — link balik ke split asal. Hilang dari state = hilang dari DB,
  /// karena updateTransaction menulis companion PENUH. Sama seperti
  /// [sourceBillId], sengaja tak punya parameter di `copyWith`.
  final String? sourceSplitId;

  /// #302 — total split sampai 1 miliar: transaksi patungan yang nominalnya
  /// TAK berubah tetap sah walau di atas batas input 100 juta.
  bool get isValid =>
      amount > 0 &&
      (amount <= 100000000 ||
          (sourceSplitId != null && amount == originalAmount));

  /// `isFixed`, `sourceBillId`, dan `sourceSplitId` sengaja TIDAK punya
  /// parameter di sini — menyediakannya sama dengan membuka kembali pintu yang
  /// C1 tutup.
  EditTransactionInProgress copyWith({
    int? amount,
    String? category,
    TransactionType? type,
    String? note,
    DateTime? date,
    Object? selectedGoalId = _kEditSentinel,
  }) => EditTransactionInProgress(
    originalId: originalId,
    originalCreatedAt: originalCreatedAt,
    amount: amount ?? this.amount,
    originalAmount: originalAmount,
    category: category ?? this.category,
    type: type ?? this.type,
    note: note ?? this.note,
    date: date ?? this.date,
    isFixed: isFixed,
    selectedGoalId: identical(selectedGoalId, _kEditSentinel)
        ? this.selectedGoalId
        : selectedGoalId as int?,
    sourceBillId: sourceBillId,
    sourceSplitId: sourceSplitId,
  );

  @override
  List<Object?> get props => [
    originalId,
    originalCreatedAt,
    amount,
    originalAmount,
    category,
    type,
    note,
    date,
    isFixed,
    selectedGoalId,
    sourceBillId,
    sourceSplitId,
  ];
}

const _kEditSentinel = Object();

final class EditTransactionLoading extends EditTransactionState {
  const EditTransactionLoading();
  @override
  List<Object> get props => [];
}

final class EditTransactionSuccess extends EditTransactionState {
  const EditTransactionSuccess();
  @override
  List<Object> get props => [];
}

final class EditTransactionError extends EditTransactionState {
  const EditTransactionError(this.message);
  final String message;
  @override
  List<Object> get props => [message];
}
