import 'package:get_it/get_it.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';
import 'package:penyintas_app/features/split/data/datasources/split_remote_datasource.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/data/repositories/split_repository_impl.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/split/domain/usecases/restore_splits.dart';
import 'package:penyintas_app/features/split/domain/usecases/commit_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/delete_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_name_suggestions.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/preview_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/record_my_share.dart';
import 'package:penyintas_app/features/split/domain/usecases/undo_delete_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_linked_transaction.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_monthly_summary.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_splits.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_detail_bloc.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';

/// DI fitur Bagi Tagihan. Fungsi PUBLIK ber-parameter `GetIt` (bukan
/// `_initX` privat) supaya test bisa menjalankannya di
/// `GetIt.asNewInstance()` dengan dependensi palsu — `init()` sungguhan
/// butuh Firebase penuh. Data & usecase = lazySingleton tanpa state akun
/// (satu-satunya state: `deletedThisSession` di writer, dikosongkan saat
/// epoch naik). BLoC split = `registerFactory` (N1, Task 17).
void registerSplit(GetIt g) {
  g
    ..registerLazySingleton<SplitLocalDatasource>(
      () => SplitLocalDatasourceImpl(g()),
    )
    ..registerLazySingleton<SplitRemoteDatasource>(
      () => SplitRemoteDatasourceImpl(g()),
    )
    ..registerLazySingleton(
      () => SplitLedgerWriter(
        db: g(),
        session: g(),
        clock: g(),
        requestFlush: () => g<SyncService>().requestFlush(),
      ),
    )
    ..registerLazySingleton<SplitRepository>(
      () => SplitRepositoryImpl(
        local: g(),
        remote: g(),
        writer: g(),
        network: g(),
        session: g(),
      ),
    )
    ..registerLazySingleton(() => PreviewSaveSplit(g(), g()))
    ..registerLazySingleton(() => CommitSaveSplit(g(), g()))
    ..registerLazySingleton(() => WatchSplits(g()))
    ..registerLazySingleton(() => RestoreSplits(g()))
    ..registerLazySingleton(() => WatchMonthlySummaries(g()))
    ..registerLazySingleton(() => WatchSplit(g()))
    ..registerLazySingleton(() => WatchLinkedTransaction(g()))
    ..registerLazySingleton(() => DeleteSplit(g()))
    ..registerLazySingleton(() => UndoDeleteSplit(g()))
    ..registerLazySingleton(() => RecordMyShare(g()))
    ..registerLazySingleton(() => GetNameSuggestions(g()))
    ..registerLazySingleton(() => GetSplitDefaults(g()));

  // N1 — SEMUA BLoC split `registerFactory`: tak ada state split di
  // singleton (bandingkan StreakBloc/ChallengeBloc yang harus di-reset
  // manual di `_redirect`). Split tidak menambah daftar itu.
  g.registerFactory(
    () => SplitListBloc(
      watchSplits: g(),
      watchSummaries: g(),
      restoreSplits: g(),
    ),
  );
  g.registerFactory(
    () => SplitEditorBloc(
      getDefaults: g(),
      watchSplit: g(),
      preferences: g(),
      clock: g(),
      previewSave: g(),
      commitSave: g(),
      analytics: g<AnalyticsService>(),
    ),
  );
  g.registerFactory(
    () => SplitDetailBloc(
      watchSplit: g(),
      watchLinkedTransaction: g(),
      deleteSplit: g(),
      recordMyShare: g(),
      getDefaults: g(),
      getCategories: g(),
      analytics: g<AnalyticsService>(),
    ),
  );
}
