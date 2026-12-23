import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

/// Transaksi `split_{id}` milik satu split (null bila belum dicatat).
class WatchLinkedTransaction
    implements StreamUseCase<TransactionEntity?, String> {
  const WatchLinkedTransaction(this._repo);
  final SplitRepository _repo;

  @override
  Stream<Either<Failure, TransactionEntity?>> call(String splitId) =>
      _repo.watchLinkedTransaction(splitId);
}
