import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

class WatchSplit implements StreamUseCase<SplitLoad, String> {
  const WatchSplit(this._repo);
  final SplitRepository _repo;

  @override
  Stream<Either<Failure, SplitLoad>> call(String splitId) =>
      _repo.watchSplit(splitId);
}
