part of 'split_detail_bloc.dart';

sealed class SplitDetailEvent extends Equatable {
  const SplitDetailEvent();
  @override
  List<Object?> get props => const [];
}

final class SplitDetailStarted extends SplitDetailEvent {
  const SplitDetailStarted(this.splitId);
  final String splitId;
  @override
  List<Object?> get props => [splitId];
}

final class SplitDeleteRequested extends SplitDetailEvent {
  const SplitDeleteRequested({required this.alsoDeleteTx});

  /// E17 — default dialog `false`.
  final bool alsoDeleteTx;
  @override
  List<Object?> get props => [alsoDeleteTx];
}

final class SplitRecordRequested extends SplitDetailEvent {
  const SplitRecordRequested(this.category);
  final String category;
  @override
  List<Object?> get props => [category];
}
