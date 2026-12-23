part of 'split_list_bloc.dart';

enum SplitListStatus { loading, loaded, failure }

/// Satu section Riwayat (S-D6). Ringkasan bulan (Task 30) tinggal di `SplitListState.summaries`.
class SplitMonthGroup extends Equatable {
  const SplitMonthGroup({required this.monthKey, required this.items});

  /// `yyyymm` = `dayKey ~/ 100` — bulan KALENDER split, bukan siklus budget.
  final int monthKey;
  final List<SplitHeader> items;

  @override
  List<Object?> get props => [monthKey, items];
}

class SplitListState extends Equatable {
  const SplitListState({
    this.status = SplitListStatus.loading,
    this.months = const [],
    this.failure,
  });

  final SplitListStatus status;
  final List<SplitMonthGroup> months;
  final Failure? failure;

  bool get isEmpty => status == SplitListStatus.loaded && months.isEmpty;

  SplitListState copyWith({
    SplitListStatus? status,
    List<SplitMonthGroup>? months,
    Failure? failure,
  }) => SplitListState(
    status: status ?? this.status,
    months: months ?? this.months,
    failure: failure,
  );

  @override
  List<Object?> get props => [status, months, failure];
}
