import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

class WatchMonthlySummaries
    implements StreamUseCase<List<SplitMonthlySummary>, NoParams> {
  const WatchMonthlySummaries(this._repo);
  final SplitRepository _repo;

  @override
  Stream<Either<Failure, List<SplitMonthlySummary>>> call(NoParams params) =>
      _repo.watchMonthlySummaries();
}
