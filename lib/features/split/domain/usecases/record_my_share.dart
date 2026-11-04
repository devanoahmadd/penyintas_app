import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

class RecordMyShareParams extends Equatable {
  const RecordMyShareParams({required this.splitId, required this.category});
  final String splitId;
  final String category;

  @override
  List<Object?> get props => [splitId, category];
}

class RecordMyShare
    implements UseCase<RecordShareOutcome, RecordMyShareParams> {
  const RecordMyShare(this._repo);
  final SplitRepository _repo;

  @override
  Future<Either<Failure, RecordShareOutcome>> call(RecordMyShareParams p) =>
      _repo.recordMyShare(splitId: p.splitId, category: p.category);
}
