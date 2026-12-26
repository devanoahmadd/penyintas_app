import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/transaction_repository.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/fixed_expense_gate.dart';

/// Jalur catat transaksi biasa. Pembayaran tagihan lewat `PayBillUseCase`;
/// keduanya memakai [FixedExpenseGate] yang sama.
class AddTransactionUseCase implements UseCase<void, TransactionEntity> {
  const AddTransactionUseCase(this._repository, this._gate);
  final TransactionRepository _repository;
  final FixedExpenseGate _gate;

  @override
  Future<Either<Failure, void>> call(TransactionEntity params) async =>
      _repository.addTransaction(await _gate.apply(params));
}
