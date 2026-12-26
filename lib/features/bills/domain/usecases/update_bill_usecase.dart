import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';

class UpdateBillUseCase {
  const UpdateBillUseCase(this._repository);
  final BillRepository _repository;

  Future<Either<Failure, void>> call({
    required int id,
    required BillProgress seen,
    required BillModel model,
  }) => _repository.updateBill(id: id, seen: seen, model: model);
}
