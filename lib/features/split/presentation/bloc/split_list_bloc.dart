import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';
import 'package:penyintas_app/features/split/domain/usecases/restore_splits.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_monthly_summary.dart';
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
  SplitListBloc({
    required WatchSplits watchSplits,
    required WatchMonthlySummaries watchSummaries,
    required RestoreSplits restoreSplits,
    Duration restoreTimeout = const Duration(seconds: 15),
  }) : _watchSplits = watchSplits,
       _watchSummaries = watchSummaries,
       _restoreSplits = restoreSplits,
       _restoreTimeout = restoreTimeout,
       super(const SplitListState()) {
    on<SplitListStarted>(_onStarted, transformer: restartable());
    on<SplitRestoreRequested>(_onRestore, transformer: droppable());
  }

  final WatchSplits _watchSplits;
  final WatchMonthlySummaries _watchSummaries;
  final RestoreSplits _restoreSplits;
  final Duration _restoreTimeout;

  /// #315 — sekali per permintaan, tanpa retry otomatis.
  Future<void> _onRestore(
    SplitRestoreRequested event,
    Emitter<SplitListState> emit,
  ) async {
    emit(
      state.copyWith(
        restore: SplitRestoreStatus.memuat,
        failure: state.failure,
      ),
    );
    var tuntas = false;
    try {
      final r = await _restoreSplits(const NoParams()).timeout(_restoreTimeout);
      tuntas = r.getOrElse(() => false);
    } on TimeoutException {
      // Batas TAMPIL, bukan pembatalan: run lanjut di latar, daftar terisi
      // lewat stream.
    }
    emit(
      state.copyWith(
        restore: tuntas ? SplitRestoreStatus.selesai : SplitRestoreStatus.gagal,
        failure: state.failure,
      ),
    );
  }

  Future<void> _onStarted(
    SplitListStarted event,
    Emitter<SplitListState> emit,
  ) {
    add(const SplitRestoreRequested());
    return Future.wait([
      emit.forEach(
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
      ),
      // Galat ringkasan tak menjatuhkan Riwayat — section tetap tampil tanpa
      // segmen. Status & failure milik stream daftar dipertahankan apa adanya.
      emit.forEach(
        _watchSummaries(const NoParams()),
        onData: (r) => r.fold(
          (_) => state,
          (l) => state.copyWith(
            summaries: {for (final s in l) s.monthKey: s},
            failure: state.failure,
          ),
        ),
      ),
    ]);
  }
}
