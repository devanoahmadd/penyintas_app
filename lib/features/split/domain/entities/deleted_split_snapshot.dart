import 'package:equatable/equatable.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

/// Semua kolom baris split, payload sebagai teks apa adanya — cukup untuk
/// memulihkan baris byte-per-byte saat Urungkan.
class SplitRowData extends Equatable {
  const SplitRowData({
    required this.id,
    required this.title,
    required this.dayKey,
    required this.mode,
    required this.total,
    required this.myShare,
    required this.paidByMe,
    required this.payloadJson,
    required this.payloadState,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final int dayKey;
  final SplitMode mode;
  final int total;
  final int myShare;
  final bool paidByMe;
  final String payloadJson;
  final SplitPayloadState payloadState;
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
    payloadJson,
    payloadState,
    createdAt,
    updatedAt,
  ];
}

/// S-D7 — dipegang callback SnackBar "Urungkan" (bukan bloc detail yang
/// sudah di-dispose, P4). [token] = sesi saat hapus; undo ditolak bila uid
/// ATAU epoch berbeda (E29).
class DeletedSplitSnapshot extends Equatable {
  const DeletedSplitSnapshot({
    required this.split,
    required this.transaction,
    required this.token,
  });

  final SplitRowData split;

  /// Null bila transaksi tertaut tak ikut dihapus (E17 default) atau tak ada.
  final TransactionEntity? transaction;
  final SessionToken token;

  @override
  List<Object?> get props => [split, transaction, token];
}
