part of 'transaction_list_bloc.dart';

sealed class TransactionListEvent extends Equatable {
  const TransactionListEvent();
}

final class LoadTransactions extends TransactionListEvent {
  const LoadTransactions({required this.from, required this.to});
  final DateTime from;
  final DateTime to;
  @override
  List<Object> get props => [from, to];
}

/// Internal: tabel transaksi berubah (mis. ditandai tersinkron di latar).
final class _TransactionsChanged extends TransactionListEvent {
  const _TransactionsChanged();
  @override
  List<Object> get props => [];
}

final class RefreshTransactions extends TransactionListEvent {
  const RefreshTransactions();
  @override
  List<Object> get props => [];
}

final class FilterChanged extends TransactionListEvent {
  const FilterChanged(this.type);
  final TransactionType? type;
  @override
  List<Object?> get props => [type];
}

final class DeleteTransactionRequested extends TransactionListEvent {
  const DeleteTransactionRequested(this.id);
  final String id;
  @override
  List<Object> get props => [id];
}

final class FilterSheetApplied extends TransactionListEvent {
  const FilterSheetApplied({this.categories, this.minAmount, this.maxAmount});
  final Set<String>? categories; // null = all categories
  final int? minAmount;
  final int? maxAmount;
  @override
  List<Object?> get props => [categories, minAmount, maxAmount];
}
