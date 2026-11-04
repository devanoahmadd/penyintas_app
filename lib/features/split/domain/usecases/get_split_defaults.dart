import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

class GetSplitDefaults implements UseCase<SplitDefaults, NoParams> {
  const GetSplitDefaults(this._repo);
  final SplitRepository _repo;

  @override
  Future<Either<Failure, SplitDefaults>> call(NoParams params) =>
      _repo.getDefaults();
}
