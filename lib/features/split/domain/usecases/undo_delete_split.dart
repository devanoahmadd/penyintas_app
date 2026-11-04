import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';

/// P4 — dipanggil callback SnackBar lewat `sl<UndoDeleteSplit>()`: lazy
/// singleton TANPA state, aman dipanggil setelah halaman detail di-dispose.
class UndoDeleteSplit implements UseCase<Unit, DeletedSplitSnapshot> {
  const UndoDeleteSplit(this._repo);
  final SplitRepository _repo;

  @override
  Future<Either<Failure, Unit>> call(DeletedSplitSnapshot snapshot) =>
      _repo.undoDeleteSplit(snapshot);
}
