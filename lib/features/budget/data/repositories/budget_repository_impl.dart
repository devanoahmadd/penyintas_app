import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/missing_pull.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_local_datasource.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:penyintas_app/features/budget/data/models/budget_limit_model.dart';
import 'package:penyintas_app/features/budget/data/models/budget_settings_model.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_limit_entity.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_settings_entity.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';

class BudgetRepositoryImpl implements BudgetRepository {
  BudgetRepositoryImpl({
    required BudgetLocalDatasource local,
    required BudgetRemoteDatasource remote,
    required OutboxWriter outbox,
    required SessionGuard session,
    required NetworkInfo networkInfo,
    required PullGuards guards,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _local = local,
       _remote = remote,
       _outbox = outbox,
       _session = session,
       _tarik = MissingPull(
         session: session,
         networkInfo: networkInfo,
         guards: guards,
         recordError: recordError,
       );

  final BudgetLocalDatasource _local;
  final BudgetRemoteDatasource _remote;
  final OutboxWriter _outbox;
  final SessionGuard _session;
  final MissingPull<BudgetLimitModel> _tarik;

  @override
  Future<Either<Failure, BudgetSettingsEntity>> getBudgetSettings() async {
    try {
      final settings = await _local.getBudgetSettings();
      if (settings == null) {
        return const Left(CacheFailure('Pengaturan anggaran belum diisi.'));
      }
      return Right(settings);
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> saveBudgetSettings(
    BudgetSettingsEntity settings,
  ) => _outbox.write((tx) async {
    await _local.saveBudgetSettings(settings);
    // Dibaca ulang: `createdAt` yang tersimpan adalah milik simpanan pertama.
    final tersimpan = await _local.getBudgetSettings() ?? settings;
    await tx.enqueue(
      path: 'budget_settings/current',
      operation: SyncOperation.update,
      data: BudgetSettingsModel.fromEntity(tersimpan).toFirestore(),
    );
  }, onError: const UnknownFailure());

  @override
  Future<Either<Failure, List<BudgetLimitEntity>>> getBudgetLimits() async {
    try {
      final limits = await _local.getBudgetLimits();
      return Right(limits);
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> saveBudgetLimit(BudgetLimitEntity limit) =>
      _outbox.write((tx) async {
        final id = await _local.saveBudgetLimit(limit);
        await tx.enqueue(
          path: 'budget_limits/${limit.category}',
          operation: SyncOperation.update,
          data: BudgetLimitModel.fromEntity(
            limit.copyWith(id: id),
          ).toFirestore(),
        );
        return id;
      }, onError: const UnknownFailure());

  @override
  Future<Either<Failure, void>> deleteBudgetLimit(
    int id,
    String categoryName,
  ) => _outbox.write((tx) async {
    await _local.deleteBudgetLimit(id);
    await tx.enqueue(
      path: 'budget_limits/$categoryName',
      operation: SyncOperation.delete,
    );
  }, onError: const UnknownFailure());

  @override
  Future<Either<Failure, int>> syncBudgetLimitsFromRemote() => _tarik(
    collection: 'budget_limits',
    fetch: _remote.getBudgetLimits,
    insert: _local.insertMissing,
  );

  @override
  Future<Either<Failure, BudgetSettingsEntity?>> syncBudgetFromRemote() async {
    try {
      final localData = await _local.getBudgetSettings();
      if (localData != null) return Right(localData);

      // Token SEBELUM tarikan. Sengaja tanpa cek `isConnected`: ia hanya
      // melihat sambungan HP, dan jawaban servernya yang menentukan.
      final token = _session.capture();
      if (token == null) return const Left(SessionChangedFailure());
      void ensureCurrent() => _session.ensureCurrent(token);

      final remoteData = await _remote.getBudgetSettings();
      if (remoteData == null) return const Right(null);

      if (remoteData.monthlyIncome <= 0) {
        final ditulis = await _local.seedBudgetDraft(
          remoteData,
          ensureCurrent: ensureCurrent,
        );
        return Right(ditulis ? null : await _local.getBudgetSettings());
      }
      final ditulis = await _local.seedBudgetSettings(
        remoteData,
        ensureCurrent: ensureCurrent,
      );
      // Pengguna sempat menyimpan selagi tarikan berjalan → isiannya menang.
      return Right(ditulis ? remoteData : await _local.getBudgetSettings());
    } on SessionChangedException {
      return const Left(SessionChangedFailure());
    } on CacheException catch (e) {
      return Left(CacheFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }
}
