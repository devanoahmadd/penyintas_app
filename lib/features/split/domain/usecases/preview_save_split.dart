import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/split/domain/usecases/split_save_params.dart';

class PreviewSaveSplit implements UseCase<SplitSaveOutcome, SplitSaveParams> {
  const PreviewSaveSplit(this._repo, this._prefs);
  final SplitRepository _repo;
  final PreferencesRepository _prefs;

  @override
  Future<Either<Failure, SplitSaveOutcome>> call(
    SplitSaveParams params,
  ) async => _repo.previewSave(await buildSplitSaveRequest(_prefs, params));
}
