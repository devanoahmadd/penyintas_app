import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/transaction_repository.dart';

class UpdateTransactionParams extends Equatable {
  const UpdateTransactionParams(this.transaction, {this.goalChanged = false});
  final TransactionEntity transaction;

  /// Pengguna memilih goal atau mengganti jenis di form ini. Tanpa itu tautan
  /// goal di baris tidak ditulis: form yang basi tidak boleh melepasnya.
  final bool goalChanged;

  @override
  List<Object?> get props => [transaction, goalChanged];
}

class UpdateTransactionUseCase
    implements UseCase<void, UpdateTransactionParams> {
  const UpdateTransactionUseCase(this._repository);
  final TransactionRepository _repository;

  @override
  Future<Either<Failure, void>> call(UpdateTransactionParams params) =>
      _repository.updateTransaction(
        params.transaction,
        goalChanged: params.goalChanged,
      );
}
