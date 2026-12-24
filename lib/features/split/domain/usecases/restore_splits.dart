import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

/// #315 — pulihkan riwayat cloud bila belum tuntas di sesi ini.
class RestoreSplits implements UseCase<bool, NoParams> {
  const RestoreSplits(this._repo);
  final SplitRepository _repo;

  @override
  Future<Either<Failure, bool>> call(NoParams params) =>
      _repo.ensureSplitsRestored();
}
