import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/database/app_database.dart'
    show SyncOperation;
import 'package:penyintas_app/core/error/exceptions.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/missing_pull.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_remote_datasource.dart';
import 'package:penyintas_app/features/transaction/data/models/category_model.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/category_repository.dart';

class CategoryRepositoryImpl implements CategoryRepository {
  CategoryRepositoryImpl({
    required CategoryLocalDatasource local,
    required CategoryRemoteDatasource remote,
    required OutboxWriter outbox,
    required SessionGuard session,
    required NetworkInfo networkInfo,
    required PullGuards guards,
    void Function(Object error, StackTrace stack)? recordError,
  }) : _local = local,
       _remote = remote,
       _outbox = outbox,
       _tarik = MissingPull(
         session: session,
         networkInfo: networkInfo,
         guards: guards,
         recordError: recordError,
       );

  final CategoryLocalDatasource _local;
  final CategoryRemoteDatasource _remote;
  final OutboxWriter _outbox;
  final MissingPull<CategoryModel> _tarik;

  @override
  Future<Either<Failure, List<CategoryEntity>>> getCategories() async {
    try {
      return Right(await _local.getCategories());
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<CategoryEntity>>> getLimitableCategories() async {
    try {
      return Right(await _local.getLimitableCategories());
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, CategoryEntity>> createCategory(
    CategoryEntity category,
  ) => _outbox.write((tx) async {
    try {
      final tersimpan = await _local.createCategory(category);
      await _antrekan(tx, tersimpan, SyncOperation.create);
      return tersimpan;
    } on CacheException catch (e) {
      tx.abort(CacheFailure(e.message));
    }
  }, onError: const UnknownFailure());

  @override
  Future<Either<Failure, void>> updateCategory(CategoryEntity category) =>
      _outbox.write((tx) async {
        final berubah = await _local.updateCategory(category);
        // Dibaca ulang: `sortOrder` dan `type` tidak ikut diubah form, jadi
        // yang dikirim harus milik baris yang tersimpan.
        final tersimpan = await _local.findCategory(category.slug);
        if (berubah == 0 || tersimpan == null) {
          tx.abort(const UnknownFailure());
        }
        await _antrekan(tx, tersimpan, SyncOperation.update);
      }, onError: const UnknownFailure());

  @override
  Future<Either<Failure, void>> deleteCategory(String slug) => _outbox.write((
    tx,
  ) async {
    await _local.deleteCategory(slug);
    await tx.enqueue(path: 'categories/$slug', operation: SyncOperation.delete);
    // Selalu, walau HP ini tidak punya limitnya: limit itu bisa saja ada
    // di cloud, dan akan kembali tanpa kategorinya saat dipulihkan.
    await tx.enqueue(
      path: 'budget_limits/$slug',
      operation: SyncOperation.delete,
    );
  }, onError: const UnknownFailure());

  @override
  Future<Either<Failure, int>> syncCategoriesFromRemote() => _tarik(
    collection: 'categories',
    fetch: _remote.getCategories,
    insert: _local.insertMissing,
  );

  Future<void> _antrekan(
    OutboxTx tx,
    CategoryModel tersimpan,
    SyncOperation operation,
  ) => tx.enqueue(
    path: 'categories/${tersimpan.slug}',
    operation: operation,
    data: tersimpan.toFirestore(now: DateTime.now()),
  );
}
