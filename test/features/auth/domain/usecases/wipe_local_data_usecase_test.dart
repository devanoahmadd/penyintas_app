import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/auth/domain/repositories/user_settings_repository.dart';
import 'package:penyintas_app/features/auth/domain/usecases/wipe_local_data_usecase.dart';

class MockUserSettingsRepository extends Mock
    implements UserSettingsRepository {}

void main() {
  late WipeLocalDataUseCase useCase;
  late MockUserSettingsRepository mockRepo;

  setUp(() {
    mockRepo = MockUserSettingsRepository();
    useCase = WipeLocalDataUseCase(mockRepo);
  });

  test('meneruskan kedua parameter ke repository', () async {
    when(
      () => mockRepo.wipeLocalData(
        signingOutUid: 'u1',
        keepSealedOnFailure: true,
      ),
    ).thenAnswer((_) async => const Right(unit));

    final result = await useCase(
      const WipeLocalDataParams(signingOutUid: 'u1', keepSealedOnFailure: true),
    );

    expect(result, const Right(unit));
  });
}
