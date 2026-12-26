import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/fixed_expense_gate.dart';

class PayBillUseCase {
  const PayBillUseCase(this._repository, this._gate);
  final BillRepository _repository;
  final FixedExpenseGate _gate;

  /// [transaction] null = pengguna sudah mencatat pengeluarannya sendiri.
  Future<Either<Failure, BillProgress>> call({
    required int billId,
    required BillProgress seen,
    TransactionEntity? transaction,
  }) async => _repository.payBill(
    billId: billId,
    seen: seen,
    transaction: transaction == null ? null : await _gate.apply(transaction),
  );
}
