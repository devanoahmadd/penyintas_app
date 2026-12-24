import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_limit_entity.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_settings_entity.dart';

abstract class BudgetRepository {
  Future<Either<Failure, BudgetSettingsEntity>> getBudgetSettings();
  Future<Either<Failure, void>> saveBudgetSettings(
    BudgetSettingsEntity settings,
  );
  Future<Either<Failure, List<BudgetLimitEntity>>> getBudgetLimits();
  Future<Either<Failure, int>> saveBudgetLimit(BudgetLimitEntity limit);
  Future<Either<Failure, void>> deleteBudgetLimit(int id, String categoryName);

  /// #247: restore budget dari cloud bila lokal kosong. Lokal-hit → no-op
  /// network. Tiga jawaban yang TIDAK boleh disamakan:
  /// - `Right(entity)`: ada, dan sudah tersimpan di lokal.
  /// - `Right(null)`: server MENJAWAB tidak ada budget yang bisa dipakai.
  /// - `Left`: belum diketahui (gagal, offline, sesi berganti). Jangan membuka
  ///   form kosong berdasarkan ini.
  ///
  /// Tanpa batas waktu sendiri; pemanggil yang membatasi tunggu.
  Future<Either<Failure, BudgetSettingsEntity?>> syncBudgetFromRemote();
}
