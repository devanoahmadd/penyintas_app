import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

class WatchSplits implements StreamUseCase<List<SplitHeader>, NoParams> {
  const WatchSplits(this._repo);
  final SplitRepository _repo;

  @override
  Stream<Either<Failure, List<SplitHeader>>> call(NoParams params) =>
      _repo.watchSplits();
}
