import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/auth/domain/repositories/user_settings_repository.dart';

class WipeLocalDataUseCase extends UseCase<Unit, WipeLocalDataParams> {
  WipeLocalDataUseCase(this._repository);
  final UserSettingsRepository _repository;

  @override
  Future<Either<Failure, Unit>> call(WipeLocalDataParams params) =>
      _repository.wipeLocalData(
        signingOutUid: params.signingOutUid,
        keepSealedOnFailure: params.keepSealedOnFailure,
      );
}

class WipeLocalDataParams extends Equatable {
  const WipeLocalDataParams({
    this.signingOutUid,
    this.keepSealedOnFailure = false,
  });

  final String? signingOutUid;
  final bool keepSealedOnFailure;

  @override
  List<Object?> get props => [signingOutUid, keepSealedOnFailure];
}
