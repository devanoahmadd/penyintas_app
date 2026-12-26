import 'package:equatable/equatable.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';

/// Tiga kolom yang ditulis pembayaran; sama dengan yang diperiksa "Urungkan".
class BillProgress extends Equatable {
  const BillProgress({
    required this.dueDate,
    required this.installmentsPaid,
    required this.status,
  });

  factory BillProgress.of(BillEntity bill) => BillProgress(
    dueDate: bill.dueDate,
    installmentsPaid: bill.installmentsPaid,
    status: bill.status,
  );

  final DateTime dueDate;
  final int installmentsPaid;
  final BillStatus status;

  @override
  List<Object?> get props => [dueDate, installmentsPaid, status];
}
