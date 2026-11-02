import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';

const _kTakDiubah = Object();

/// Masukan kalkulator = isi payload tanpa snapshot (§6.3). Mode Rata hanya
/// memakai [equalTotal]; Per item memakai items + helper + override (S-B3).
class SplitDraft extends Equatable {
  const SplitDraft({
    required this.mode,
    required this.participants,
    required this.payerId,
    this.items = const [],
    this.equalTotal,
    this.taxBp = 0,
    this.serviceBp = 0,
    this.discount = 0,
    this.totalOverride,
  });

  final SplitMode mode;
  final List<SplitParticipant> participants;
  final String payerId;
  final List<SplitItem> items;
  final int? equalTotal;
  final int taxBp;
  final int serviceBp;
  final int discount;
  final int? totalOverride;

  SplitParticipant get me => participants.firstWhere((p) => p.isMe);
  List<SplitParticipant> get sharers => [
    for (final p in participants)
      if (p.sharing) p,
  ];

  /// [equalTotal] & [totalOverride] memakai sentinel: `copyWith()` membiarkan,
  /// `copyWith(totalOverride: null)` mengosongkan.
  SplitDraft copyWith({
    SplitMode? mode,
    List<SplitParticipant>? participants,
    String? payerId,
    List<SplitItem>? items,
    Object? equalTotal = _kTakDiubah,
    int? taxBp,
    int? serviceBp,
    int? discount,
    Object? totalOverride = _kTakDiubah,
  }) => SplitDraft(
    mode: mode ?? this.mode,
    participants: participants ?? this.participants,
    payerId: payerId ?? this.payerId,
    items: items ?? this.items,
    equalTotal: identical(equalTotal, _kTakDiubah)
        ? this.equalTotal
        : equalTotal as int?,
    taxBp: taxBp ?? this.taxBp,
    serviceBp: serviceBp ?? this.serviceBp,
    discount: discount ?? this.discount,
    totalOverride: identical(totalOverride, _kTakDiubah)
        ? this.totalOverride
        : totalOverride as int?,
  );

  @override
  List<Object?> get props => [
    mode,
    participants,
    payerId,
    items,
    equalTotal,
    taxBp,
    serviceBp,
    discount,
    totalOverride,
  ];
}
