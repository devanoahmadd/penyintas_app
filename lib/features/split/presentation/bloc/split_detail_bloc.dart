import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/usecases/delete_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/record_my_share.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_linked_transaction.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_categories_usecase.dart';

part 'split_detail_event.dart';
part 'split_detail_state.dart';

/// Detail split (§4.4). N1 — `registerFactory`.
class SplitDetailBloc extends Bloc<SplitDetailEvent, SplitDetailState> {
  SplitDetailBloc({
    required WatchSplit watchSplit,
    required WatchLinkedTransaction watchLinkedTransaction,
    required DeleteSplit deleteSplit,
    required RecordMyShare recordMyShare,
    required GetSplitDefaults getDefaults,
    required GetCategoriesUseCase getCategories,
    AnalyticsService? analytics,
  }) : _analytics = analytics,
       _watchSplit = watchSplit,
       _watchLinked = watchLinkedTransaction,
       _delete = deleteSplit,
       _record = recordMyShare,
       _getDefaults = getDefaults,
       _getCategories = getCategories,
       super(const SplitDetailState()) {
    on<SplitDetailStarted>(_onStarted, transformer: restartable());
    on<SplitDeleteRequested>(_onDelete, transformer: droppable());
    on<SplitRecordRequested>(_onRecord, transformer: droppable());
  }

  final WatchSplit _watchSplit;
  final WatchLinkedTransaction _watchLinked;
  final DeleteSplit _delete;
  final RecordMyShare _record;
  final GetSplitDefaults _getDefaults;
  final GetCategoriesUseCase _getCategories;
  final AnalyticsService? _analytics;
  String _splitId = '';

  Future<void> _onStarted(
    SplitDetailStarted e,
    Emitter<SplitDetailState> emit,
  ) async {
    _splitId = e.splitId;
    final kategori = (await _getCategories(const NoParams())).fold(
      (_) => const <CategoryEntity>[],
      (l) => [
        for (final c in l)
          if (c.isExpense) c,
      ],
    );
    final bawaan = (await _getDefaults(
      const NoParams(),
    )).fold((_) => null, (d) => d.category);
    emit(state.copyWith(expenseCategories: kategori, defaultCategory: bawaan));
    await Future.wait([
      emit.forEach<Either<Failure, SplitLoad>>(
        _watchSplit(e.splitId),
        onData: _dariMuat,
      ),
      emit.forEach<Either<Failure, TransactionEntity?>>(
        _watchLinked(e.splitId),
        onData: (r) =>
            r.fold((_) => state, (tx) => state.copyWith(linkedTx: tx)),
      ),
    ]);
  }

  /// P4 — selama `deleting`/`deleted`, emisi stream split DIABAIKAN: urutan
  /// emisi stream Drift vs selesainya Future hapus tak dijamin.
  SplitDetailState _dariMuat(Either<Failure, SplitLoad> r) {
    if (state.status == SplitDetailStatus.deleting ||
        state.status == SplitDetailStatus.deleted) {
      return state;
    }
    return r.fold(
      // Galat stream: belum ada data → loadFailed (failure SENGAJA kosong agar
      // SnackBar "belum tersimpan" tak terpicu); sudah ada data → biarkan.
      (_) => state.status == SplitDetailStatus.loading
          ? state.copyWith(status: SplitDetailStatus.loadFailed)
          : state,
      (l) => switch (l) {
        SplitLoaded(:final record) => state.copyWith(
          status: SplitDetailStatus.loaded,
          record: record,
          header: record.header,
        ),
        SplitUnopenable(:final header) => state.copyWith(
          status: SplitDetailStatus.unopenable,
          record: null,
          header: header,
        ),
        SplitMissing() => state.copyWith(status: SplitDetailStatus.missing),
      },
    );
  }

  Future<void> _onDelete(
    SplitDeleteRequested e,
    Emitter<SplitDetailState> emit,
  ) async {
    final sebelum = state.status;
    if (sebelum == SplitDetailStatus.deleting ||
        sebelum == SplitDetailStatus.deleted) {
      return;
    }
    // P4 — penanda DULU, baru usecase dipanggil.
    emit(state.copyWith(status: SplitDetailStatus.deleting, failure: null));
    final r = await _delete(
      DeleteSplitParams(splitId: _splitId, alsoDeleteTx: e.alsoDeleteTx),
    );
    emit(
      r.fold(
        (f) => state.copyWith(
          status: sebelum,
          failure: f is SessionChangedFailure ? null : f,
          failedAction: SplitDetailAction.delete,
        ),
        (snap) =>
            state.copyWith(status: SplitDetailStatus.deleted, deleted: snap),
      ),
    );
  }

  Future<void> _onRecord(
    SplitRecordRequested e,
    Emitter<SplitDetailState> emit,
  ) async {
    // Kosongkan galat lama DULU: galat identik dua kali berturut-turut
    // menghasilkan state sama, sehingga SnackBar kedua tak akan terpicu.
    emit(state.copyWith(failure: null));
    final r = await _record(
      RecordMyShareParams(splitId: _splitId, category: e.category),
    );
    emit(
      r.fold(
        (f) => state.copyWith(
          failure: f is SessionChangedFailure ? null : f,
          failedAction: SplitDetailAction.record,
        ),
        (o) {
          // Dipanggil hanya untuk hasil `recorded` (bukan alreadyRecorded).
          if (o == RecordShareOutcome.recorded) _catatBagianDicatat();
          return state.copyWith(
            lastRecord: o,
            recordSeq: state.recordSeq + 1,
            failure: null,
          );
        },
      ),
    );
  }

  void _catatBagianDicatat() {
    final an = _analytics;
    if (an == null) return;
    catatTelemetri(an.logSplitRecorded);
  }
}
