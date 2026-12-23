part of 'split_list_bloc.dart';

sealed class SplitListEvent extends Equatable {
  const SplitListEvent();
  @override
  List<Object?> get props => const [];
}

/// Berlangganan Riwayat. `restartable()` — aman dikirim ulang.
final class SplitListStarted extends SplitListEvent {
  const SplitListStarted();
}
