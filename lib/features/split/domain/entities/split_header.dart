import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';

/// Baris split TANPA payload — cukup untuk Riwayat, badge, ringkasan (R1).
class SplitHeader extends Equatable {
  const SplitHeader({
    required this.id,
    required this.title,
    required this.dayKey,
    required this.mode,
    required this.total,
    required this.myShare,
    required this.paidByMe,
    required this.payloadState,
    required this.isRecorded,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;

  /// Judul PENGGUNA ("" = judul default dirender `splitDisplayTitle`).
  final String title;
  final int dayKey;
  final SplitMode mode;
  final int total;
  final int myShare;
  final bool paidByMe;
  final SplitPayloadState payloadState;

  /// `EXISTS transactions WHERE txId = 'split_' || id` — diturunkan, bukan disimpan.
  final bool isRecorded;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  List<Object?> get props => [
    id,
    title,
    dayKey,
    mode,
    total,
    myShare,
    paidByMe,
    payloadState,
    isRecorded,
    createdAt,
    updatedAt,
  ];
}
