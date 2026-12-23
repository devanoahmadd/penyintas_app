import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_splits.dart';

part 'split_list_event.dart';
part 'split_list_state.dart';

/// Input sudah terurut `dayKey` turun (datasource). Murni — dipakai juga test.
List<SplitMonthGroup> groupSplitsByMonth(List<SplitHeader> headers) {
  final hasil = <SplitMonthGroup>[];
  for (final h in headers) {
    final bulan = h.dayKey ~/ 100;
    if (hasil.isEmpty || hasil.last.monthKey != bulan) {
      hasil.add(SplitMonthGroup(monthKey: bulan, items: [h]));
    } else {
      hasil[hasil.length - 1] = SplitMonthGroup(
        monthKey: bulan,
        items: [...hasil.last.items, h],
      );
    }
  }
  return hasil;
}

/// N1 — `registerFactory`; tak ada state split di singleton.
class SplitListBloc extends Bloc<SplitListEvent, SplitListState> {
  SplitListBloc({required WatchSplits watchSplits})
    : _watchSplits = watchSplits,
      super(const SplitListState()) {
    on<SplitListStarted>(_onStarted, transformer: restartable());
  }

  final WatchSplits _watchSplits;

  Future<void> _onStarted(
    SplitListStarted event,
    Emitter<SplitListState> emit,
  ) => emit.forEach(
    _watchSplits(const NoParams()),
    onData: (r) => r.fold(
      // V12 — galat SETELAH data tampil tak menghapus data; hanya layar
      // kosong yang menampilkan pesan galat muat.
      (f) => state.status == SplitListStatus.loaded
          ? state.copyWith(failure: f)
          : state.copyWith(status: SplitListStatus.failure, failure: f),
      (headers) => state.copyWith(
        status: SplitListStatus.loaded,
        months: groupSplitsByMonth(headers),
        failure: null,
      ),
    ),
  );
}
