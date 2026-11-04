import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

class DeleteSplitParams extends Equatable {
  const DeleteSplitParams({required this.splitId, required this.alsoDeleteTx});
  final String splitId;

  /// E17 — default `false` di dialog.
  final bool alsoDeleteTx;

  @override
  List<Object?> get props => [splitId, alsoDeleteTx];
}

class DeleteSplit implements UseCase<DeletedSplitSnapshot, DeleteSplitParams> {
  const DeleteSplit(this._repo);
  final SplitRepository _repo;

  @override
  Future<Either<Failure, DeletedSplitSnapshot>> call(DeleteSplitParams p) =>
      _repo.deleteSplit(splitId: p.splitId, alsoDeleteTx: p.alsoDeleteTx);
}
