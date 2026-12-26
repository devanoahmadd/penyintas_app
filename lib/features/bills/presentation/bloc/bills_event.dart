part of 'bills_bloc.dart';

sealed class BillsEvent extends Equatable {
  const BillsEvent();

  @override
  List<Object?> get props => [];
}

/// Subscribe ke stream tagihan aktif (Drift `watchActiveBills`).
/// `restartable()` — subscription lama dibatalkan saat event baru masuk.
final class BillsSubscribed extends BillsEvent {
  const BillsSubscribed();
}

final class BillAdded extends BillsEvent {
  const BillAdded(this.bill);

  final BillModel bill;

  @override
  List<Object?> get props => [bill];
}

final class BillUpdated extends BillsEvent {
  const BillUpdated({
    required this.id,
    required this.seen,
    required this.model,
  });

  /// PK lokal tagihan yang diubah.
  final int id;

  /// Keadaan tagihan saat form dibuka, bukan keadaan terkini di bloc.
  final BillProgress seen;
  final BillModel model;

  @override
  List<Object?> get props => [id, seen, model];
}

final class BillDeleted extends BillsEvent {
  const BillDeleted(this.id);

  final int id;

  @override
  List<Object?> get props => [id];
}

/// "Tandai lunas" (spec §5): transaksi (kecuali opt-out) dan majunya tagihan
/// tersimpan sekaligus, lalu UndoSnapshot.
final class BillMarkedPaid extends BillsEvent {
  const BillMarkedPaid({
    required this.billId,
    required this.seen,
    required this.actualAmount,
    required this.paidDate,
    required this.includeAsFixed,
    required this.optOutTransaction,
  });

  /// PK lokal bill yang dibayar.
  final int billId;

  /// Keadaan tagihan yang tampil di sheet. Pembayaran ditolak bila sudah beda.
  final BillProgress seen;

  /// Nominal aktual yang dibayar (bisa beda dari estimasi bill).
  final int actualAmount;

  /// Tanggal pembayaran — dipakai sebagai `date` transaksi.
  final DateTime paidDate;

  /// Catat transaksi sebagai kebutuhan tetap (decoupling §4.2: dari EVENT,
  /// BUKAN derive dari `category == 'fixed'`).
  final bool includeAsFixed;

  /// Bila true: TIDAK membuat transaksi (advance bill tetap jalan).
  final bool optOutTransaction;

  @override
  List<Object?> get props => [
    billId,
    seen,
    actualAmount,
    paidDate,
    includeAsFixed,
    optOutTransaction,
  ];
}

/// "Batal lunas" / undo (spec §6.5): restore state bill PERSIS dari snapshot
/// (BUKAN recompute/hitung mundur) + hapus transaksi bila ada (txId != null).
final class BillPaymentUndone extends BillsEvent {
  const BillPaymentUndone(this.snapshot);

  final UndoSnapshot snapshot;

  @override
  List<Object?> get props => [snapshot];
}
