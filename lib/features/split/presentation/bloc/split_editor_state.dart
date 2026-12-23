part of 'split_editor_bloc.dart';

enum SplitEditorStatus {
  loading,
  editing,
  saving,
  confirmDeleteRecord,
  saved,
  notFound,
}

const _kTetap = Object();

class SplitEditorState extends Equatable {
  const SplitEditorState({
    required this.status,
    required this.splitId,
    required this.isEdit,
    required this.mode,
    required this.participants,
    required this.payerId,
    required this.equalTotal,
    required this.items,
    required this.taxBp,
    required this.serviceBp,
    required this.discount,
    required this.totalOverride,
    required this.title,
    required this.dayKey,
    required this.todayKey,
    required this.originalDayKey,
    required this.isRecorded,
    required this.meName,
    required this.result,
    required this.dirty,
    this.taxInputInvalid = false,
    this.serviceInputInvalid = false,
    this.meItemMemory = const {},
    this.confirmAmount,
    this.failure,
  });

  factory SplitEditorState.awal() => const SplitEditorState(
    status: SplitEditorStatus.loading,
    splitId: '',
    isEdit: false,
    mode: SplitMode.equal,
    participants: [
      SplitParticipant(id: 'p0', name: '', isMe: true, sharing: true),
    ],
    payerId: 'p0',
    equalTotal: null,
    items: [],
    taxBp: 0,
    serviceBp: 0,
    discount: 0,
    totalOverride: null,
    title: '',
    dayKey: 0,
    todayKey: 0,
    originalDayKey: null,
    isRecorded: false,
    meName: null,
    result: SplitResult(
      grandTotal: 0,
      shares: {},
      myShare: 0,
      unassignedItemIds: {},
      invalidReasons: [],
    ),
    dirty: false,
  );

  final SplitEditorStatus status;
  final String splitId;
  final bool isEdit;
  final SplitMode mode;
  final List<SplitParticipant> participants;
  final String payerId;

  /// Draft Rata — dipertahankan saat mode Per item aktif (E22).
  final int? equalTotal;

  /// Draft Per item — dipertahankan saat mode Rata aktif (E22).
  final List<SplitItem> items;
  final int taxBp;
  final int serviceBp;
  final int discount;
  final int? totalOverride;
  final String title;
  final int dayKey;

  /// `localDayKey(now)` saat editor dibuka (C3) — dipakai picker Task 20.
  final int todayKey;

  /// `dayKey` split saat dibuka (edit) — `firstDate` picker (E24) & keterangan S-D8.
  final int? originalDayKey;
  final bool isRecorded;

  /// `displayName` ternormalisasi — sumber `selfNameKeys` (N6).
  final String? meName;
  final SplitResult result;
  final bool dirty;

  /// Teks field PPN / Service di layar tak sah (mis. "11,555"), sementara
  /// `taxBp` / `serviceBp` masih memegang nilai sah terakhir. Selama true,
  /// simpan terkunci supaya angka tersimpan = angka yang terlihat.
  final bool taxInputInvalid;
  final bool serviceInputInvalid;

  /// L6 — memori SESI editor: item yang ditanggung Aku sebelum sakelar dimatikan.
  final Set<String> meItemMemory;

  /// E8 — nominal transaksi tertaut untuk dialog konfirmasi.
  final int? confirmAmount;
  final Failure? failure;

  SplitParticipant get me => participants.firstWhere((p) => p.isMe);

  /// Draft MODE AKTIF saja (S-B3) — yang dihitung & disimpan.
  SplitDraft get draft {
    final perItem = mode == SplitMode.itemized;
    return SplitDraft(
      mode: mode,
      participants: participants,
      payerId: payerId,
      items: perItem ? items : const [],
      equalTotal: perItem ? null : equalTotal,
      taxBp: perItem ? taxBp : 0,
      serviceBp: perItem ? serviceBp : 0,
      discount: perItem ? discount : 0,
      totalOverride: perItem ? totalOverride : null,
    );
  }

  bool get titleTooLong => !fitsTitle(cleanText(title));

  /// V19 — peringatan non-blokir: hasil sah tetapi ada penanggung berbagian 0
  /// (item Rp 1 dibagi 3, diskon besar, override ekstrem).
  bool get zeroShareWarning =>
      result.isValid && result.shares.values.any((v) => v == 0);

  /// Mode Per item dengan teks persen PPN/Service tak sah di layar.
  bool get percentInputInvalid =>
      mode == SplitMode.itemized && (taxInputInvalid || serviceInputInvalid);

  /// Persen tak terbaca hanya mengunci bila total bergantung padanya; dengan
  /// Total di struk terisi, persen tak dipakai (M12).
  bool get percentBlocksSave => percentInputInvalid && totalOverride == null;

  bool get canSave =>
      status == SplitEditorStatus.editing &&
      result.isValid &&
      !titleTooLong &&
      !percentBlocksSave;

  /// Selaras `SplitCalculator.normalize`: override == hitungan tetap aktif bila
  /// persennya di luar rentang atau tak terbaca.
  bool get overrideActive =>
      mode == SplitMode.itemized &&
      totalOverride != null &&
      (totalOverride != result.helperTotal ||
          percentInputInvalid ||
          !SplitCalculator.helperBpValid(draft));

  /// E4 — non-blokir: override > 2× atau < ½ subtotal.
  bool get overrideWarning {
    if (!overrideActive || result.subtotal == 0) return false;
    final o = totalOverride!;
    return o > result.subtotal * kSplitOverrideWarnFactor ||
        o * kSplitOverrideWarnFactor < result.subtotal;
  }

  SplitEditorState copyWith({
    SplitEditorStatus? status,
    String? splitId,
    bool? isEdit,
    SplitMode? mode,
    List<SplitParticipant>? participants,
    String? payerId,
    Object? equalTotal = _kTetap,
    List<SplitItem>? items,
    int? taxBp,
    int? serviceBp,
    int? discount,
    Object? totalOverride = _kTetap,
    String? title,
    int? dayKey,
    int? todayKey,
    Object? originalDayKey = _kTetap,
    bool? isRecorded,
    Object? meName = _kTetap,
    SplitResult? result,
    bool? dirty,
    bool? taxInputInvalid,
    bool? serviceInputInvalid,
    Set<String>? meItemMemory,
    Object? confirmAmount = _kTetap,
    Object? failure = _kTetap,
  }) => SplitEditorState(
    status: status ?? this.status,
    splitId: splitId ?? this.splitId,
    isEdit: isEdit ?? this.isEdit,
    mode: mode ?? this.mode,
    participants: participants ?? this.participants,
    payerId: payerId ?? this.payerId,
    equalTotal: identical(equalTotal, _kTetap)
        ? this.equalTotal
        : equalTotal as int?,
    items: items ?? this.items,
    taxBp: taxBp ?? this.taxBp,
    serviceBp: serviceBp ?? this.serviceBp,
    discount: discount ?? this.discount,
    totalOverride: identical(totalOverride, _kTetap)
        ? this.totalOverride
        : totalOverride as int?,
    title: title ?? this.title,
    dayKey: dayKey ?? this.dayKey,
    todayKey: todayKey ?? this.todayKey,
    originalDayKey: identical(originalDayKey, _kTetap)
        ? this.originalDayKey
        : originalDayKey as int?,
    isRecorded: isRecorded ?? this.isRecorded,
    meName: identical(meName, _kTetap) ? this.meName : meName as String?,
    result: result ?? this.result,
    dirty: dirty ?? this.dirty,
    taxInputInvalid: taxInputInvalid ?? this.taxInputInvalid,
    serviceInputInvalid: serviceInputInvalid ?? this.serviceInputInvalid,
    meItemMemory: meItemMemory ?? this.meItemMemory,
    confirmAmount: identical(confirmAmount, _kTetap)
        ? this.confirmAmount
        : confirmAmount as int?,
    failure: identical(failure, _kTetap) ? this.failure : failure as Failure?,
  );

  @override
  List<Object?> get props => [
    status,
    splitId,
    isEdit,
    mode,
    participants,
    payerId,
    equalTotal,
    items,
    taxBp,
    serviceBp,
    discount,
    totalOverride,
    title,
    dayKey,
    todayKey,
    originalDayKey,
    isRecorded,
    meName,
    result,
    dirty,
    taxInputInvalid,
    serviceInputInvalid,
    meItemMemory,
    confirmAmount,
    failure,
  ];
}
