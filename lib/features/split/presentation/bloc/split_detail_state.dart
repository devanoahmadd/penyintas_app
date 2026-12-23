part of 'split_detail_bloc.dart';

enum SplitDetailStatus {
  loading,

  /// Stream split gagal sebelum ada data sama sekali (bukan split rusak).
  loadFailed,
  loaded,
  unopenable,
  missing,
  deleting,
  deleted,
}

enum SplitDetailAction { delete, record }

const _kTetap = Object();

class SplitDetailState extends Equatable {
  const SplitDetailState({
    this.status = SplitDetailStatus.loading,
    this.record,
    this.header,
    this.linkedTx,
    this.expenseCategories = const [],
    this.defaultCategory,
    this.deleted,
    this.lastRecord,
    this.recordSeq = 0,
    this.failure,
    this.failedAction,
  });

  final SplitDetailStatus status;

  /// Ada bila `loaded`.
  final SplitRecord? record;

  /// Ada bila `loaded` atau `unopenable`.
  final SplitHeader? header;
  final TransactionEntity? linkedTx;
  final List<CategoryEntity> expenseCategories;
  final String? defaultCategory;

  /// P4 — snapshot untuk Urungkan (dipegang callback SnackBar, bukan bloc).
  final DeletedSplitSnapshot? deleted;
  final RecordShareOutcome? lastRecord;

  /// Naik tiap hasil catat — pemicu SnackBar sekali per aksi.
  final int recordSeq;
  final Failure? failure;
  final SplitDetailAction? failedAction;

  SplitDetailState copyWith({
    SplitDetailStatus? status,
    Object? record = _kTetap,
    Object? header = _kTetap,
    Object? linkedTx = _kTetap,
    List<CategoryEntity>? expenseCategories,
    Object? defaultCategory = _kTetap,
    Object? deleted = _kTetap,
    Object? lastRecord = _kTetap,
    int? recordSeq,
    Object? failure = _kTetap,
    Object? failedAction = _kTetap,
  }) => SplitDetailState(
    status: status ?? this.status,
    record: identical(record, _kTetap) ? this.record : record as SplitRecord?,
    header: identical(header, _kTetap) ? this.header : header as SplitHeader?,
    linkedTx: identical(linkedTx, _kTetap)
        ? this.linkedTx
        : linkedTx as TransactionEntity?,
    expenseCategories: expenseCategories ?? this.expenseCategories,
    defaultCategory: identical(defaultCategory, _kTetap)
        ? this.defaultCategory
        : defaultCategory as String?,
    deleted: identical(deleted, _kTetap)
        ? this.deleted
        : deleted as DeletedSplitSnapshot?,
    lastRecord: identical(lastRecord, _kTetap)
        ? this.lastRecord
        : lastRecord as RecordShareOutcome?,
    recordSeq: recordSeq ?? this.recordSeq,
    failure: identical(failure, _kTetap) ? this.failure : failure as Failure?,
    failedAction: identical(failedAction, _kTetap)
        ? this.failedAction
        : failedAction as SplitDetailAction?,
  );

  @override
  List<Object?> get props => [
    status,
    record,
    header,
    linkedTx,
    expenseCategories,
    defaultCategory,
    deleted,
    lastRecord,
    recordSeq,
    failure,
    failedAction,
  ];
}
