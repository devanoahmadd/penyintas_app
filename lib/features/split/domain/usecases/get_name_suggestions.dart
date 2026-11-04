import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

class GetNameSuggestions implements UseCase<List<String>, Set<String>> {
  const GetNameSuggestions(this._repo);
  final SplitRepository _repo;

  /// [excludeNameKeys] = `nameKey` nama yang SUDAH ada di draft.
  @override
  Future<Either<Failure, List<String>>> call(Set<String> excludeNameKeys) =>
      _repo.getNameSuggestions(excludeNameKeys: excludeNameKeys);
}
