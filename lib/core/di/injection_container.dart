import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart'
    show ResultSetImplementation, TableUpdateQuery;
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:local_auth/local_auth.dart';
import 'package:penyintas_app/core/notification/notification_launch_holder.dart';
import 'package:penyintas_app/features/split/presentation/utils/split_share_cache.dart';
import 'package:penyintas_app/features/app_lock/data/datasources/app_lock_secure_store.dart';
import 'package:penyintas_app/features/app_lock/data/datasources/biometric_datasource.dart';
import 'package:penyintas_app/features/app_lock/data/repositories/app_lock_repository_impl.dart';
import 'package:penyintas_app/features/app_lock/domain/repositories/app_lock_repository.dart';
import 'package:penyintas_app/features/app_lock/presentation/cubit/app_lock_cubit.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_local_datasource.dart';
import 'package:penyintas_app/features/notification/data/datasources/token_owner_store_impl.dart';
import 'package:penyintas_app/features/notification/domain/repositories/token_owner_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:penyintas_app/features/auth/data/datasources/account_deletion_marker_impl.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';
import 'package:penyintas_app/features/auth/domain/repositories/account_deletion_marker.dart';
import 'package:penyintas_app/features/notification/data/services/daily_reminder_scheduler.dart';
import 'package:penyintas_app/features/notification/data/services/pending_token_release.dart';
import 'package:penyintas_app/features/report/data/datasources/report_local_datasource.dart';
import 'package:penyintas_app/features/report/data/datasources/report_remote_datasource.dart';
import 'package:penyintas_app/features/report/data/repositories/report_repository_impl.dart';
import 'package:penyintas_app/features/report/domain/repositories/report_repository.dart';
import 'package:penyintas_app/features/report/domain/usecases/get_ai_insight_usecase.dart';
import 'package:penyintas_app/features/report/domain/usecases/get_monthly_report_usecase.dart';
import 'package:penyintas_app/features/report/presentation/bloc/report_bloc.dart';
import 'package:penyintas_app/features/notification/data/datasources/notification_remote_datasource.dart';
import 'package:penyintas_app/features/notification/data/datasources/push_preference_local_datasource.dart';
import 'package:penyintas_app/features/notification/data/repositories/notification_repository_impl.dart';
import 'package:penyintas_app/features/notification/domain/repositories/notification_repository.dart';
import 'package:penyintas_app/features/notification/domain/usecases/cancel_daily_reminder_usecase.dart';
import 'package:penyintas_app/features/notification/domain/usecases/register_fcm_token_usecase.dart';
import 'package:penyintas_app/features/notification/domain/usecases/request_permission_usecase.dart';
import 'package:penyintas_app/features/notification/domain/usecases/schedule_daily_reminder_usecase.dart';
import 'package:penyintas_app/features/notification/domain/usecases/set_push_preference_usecase.dart';
import 'package:penyintas_app/features/notification/domain/usecases/unregister_fcm_token_usecase.dart';
import 'package:penyintas_app/features/notification/presentation/bloc/notification_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/home_widget/home_widget_publisher.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/routing/app_router.dart';
import 'package:penyintas_app/core/routing/bootstrap_coordinator.dart';
import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/features/challenge/data/datasources/challenge_local_datasource.dart';
import 'package:penyintas_app/features/challenge/data/datasources/challenge_remote_datasource.dart';
import 'package:penyintas_app/features/challenge/data/datasources/challenge_settings_datasource.dart';
import 'package:penyintas_app/features/challenge/data/ports/challenge_environment_port_impl.dart';
import 'package:penyintas_app/features/challenge/data/repositories/challenge_repository_impl.dart';
import 'package:penyintas_app/features/challenge/domain/ports/challenge_environment_port.dart';
import 'package:penyintas_app/features/challenge/domain/repositories/challenge_repository.dart';
import 'package:penyintas_app/features/challenge/domain/usecases/change_challenge_category.dart';
import 'package:penyintas_app/features/challenge/domain/usecases/ensure_and_resolve_challenge.dart';
import 'package:penyintas_app/features/challenge/domain/usecases/mark_challenge_result_seen.dart';
import 'package:penyintas_app/features/challenge/domain/usecases/set_challenge_enabled.dart';
import 'package:penyintas_app/features/challenge/domain/usecases/skip_challenge_week.dart';
import 'package:penyintas_app/features/challenge/domain/usecases/watch_challenge_snapshot.dart';
import 'package:penyintas_app/features/challenge/presentation/bloc/challenge_bloc.dart';
import 'package:penyintas_app/features/challenge/presentation/bloc/challenge_event.dart';
import 'package:penyintas_app/core/routing/onboarding_guard.dart';
import 'package:penyintas_app/core/di/split_injection.dart';
import 'package:penyintas_app/core/session/data_owner_guard.dart';
import 'package:penyintas_app/core/session/pending_exit.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:penyintas_app/features/auth/data/datasources/user_settings_remote_datasource.dart';
import 'package:penyintas_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:penyintas_app/features/auth/data/repositories/user_settings_repository_impl.dart';
import 'package:penyintas_app/features/auth/data/services/google_sign_in_service.dart';
import 'package:penyintas_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:penyintas_app/features/auth/domain/repositories/user_settings_repository.dart';
import 'package:penyintas_app/features/auth/domain/usecases/get_current_user_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/google_sign_in_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/push_user_settings_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sign_in_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sign_out_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sign_up_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/sync_user_settings_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/watch_auth_state_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/wipe_local_data_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/delete_account_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/reload_user_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/send_email_verification_usecase.dart';
import 'package:penyintas_app/features/auth/domain/usecases/send_password_reset_usecase.dart';
import 'package:penyintas_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:penyintas_app/features/auth/presentation/cubit/email_verification_cubit.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';
import 'package:penyintas_app/features/onboarding/data/repositories/onboarding_repository_impl.dart';
import 'package:penyintas_app/features/onboarding/domain/repositories/onboarding_repository.dart';
import 'package:penyintas_app/features/onboarding/domain/usecases/calculate_daily_budget_usecase.dart';
import 'package:penyintas_app/features/onboarding/domain/usecases/load_partial_onboarding_usecase.dart';
import 'package:penyintas_app/features/onboarding/domain/usecases/save_partial_onboarding_usecase.dart';
import 'package:penyintas_app/features/onboarding/domain/usecases/clear_partial_onboarding_usecase.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_local_datasource.dart';
import 'package:penyintas_app/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:penyintas_app/features/budget/data/repositories/budget_repository_impl.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/budget/domain/usecases/delete_budget_limit_usecase.dart';
import 'package:penyintas_app/features/budget/domain/usecases/get_budget_limits_usecase.dart';
import 'package:penyintas_app/features/budget/domain/usecases/get_budget_overview_usecase.dart';
import 'package:penyintas_app/features/budget/domain/usecases/get_budget_settings_usecase.dart';
import 'package:penyintas_app/features/budget/domain/usecases/save_budget_limit_usecase.dart';
import 'package:penyintas_app/features/budget/domain/usecases/save_budget_settings_usecase.dart';
import 'package:penyintas_app/features/budget/presentation/bloc/budget_limits_bloc.dart';
import 'package:penyintas_app/features/budget/presentation/bloc/budget_settings_bloc.dart';
import 'package:penyintas_app/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:penyintas_app/features/onboarding/presentation/cubit/onboarding_draft_cubit.dart';
import 'package:penyintas_app/features/onboarding/presentation/cubit/profile_setup_cubit.dart';
import 'package:penyintas_app/features/profile/presentation/cubit/profile_edit_cubit.dart';
import 'package:penyintas_app/features/profile/presentation/cubit/profile_summary_cubit.dart';
import 'package:penyintas_app/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_remote_datasource.dart';
import 'package:penyintas_app/features/transaction/data/repositories/transaction_repository_impl.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/transaction_repository.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/add_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/fixed_expense_gate.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/delete_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_transactions_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/update_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/watch_today_transactions_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/add_transaction_bloc.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/sync/pull_guard.dart';
import 'package:penyintas_app/core/sync/sent_paths.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/challenge/data/challenge_unsent_source.dart';
import 'package:penyintas_app/features/preferences/data/profile_unsent_source.dart';
import 'package:penyintas_app/features/streak/data/streak_unsent_source.dart';
import 'package:penyintas_app/features/transaction/data/transaction_unsent_source.dart';
import 'package:penyintas_app/features/dashboard/data/repositories/dashboard_repository_impl.dart';
import 'package:penyintas_app/features/dashboard/domain/repositories/dashboard_repository.dart';
import 'package:penyintas_app/features/dashboard/domain/usecases/calculate_days_to_live_usecase.dart';
import 'package:penyintas_app/features/dashboard/domain/usecases/get_dashboard_usecase.dart';
import 'package:penyintas_app/features/dashboard/presentation/bloc/dashboard_bloc.dart';
import 'package:penyintas_app/features/survival/data/datasources/survival_local_datasource.dart';
import 'package:penyintas_app/features/survival/data/datasources/survival_remote_datasource.dart';
import 'package:penyintas_app/features/survival/data/repositories/survival_repository_impl.dart';
import 'package:penyintas_app/features/survival/domain/repositories/survival_repository.dart';
import 'package:penyintas_app/features/survival/domain/usecases/clear_survival_activated_usecase.dart';
import 'package:penyintas_app/features/survival/domain/usecases/get_survival_mode_usecase.dart';
import 'package:penyintas_app/features/survival/domain/usecases/get_survival_tips_usecase.dart';
import 'package:penyintas_app/features/survival/domain/usecases/record_survival_activated_usecase.dart';
import 'package:penyintas_app/features/goal/data/datasources/goal_local_datasource.dart';
import 'package:penyintas_app/features/goal/data/datasources/goal_remote_datasource.dart';
import 'package:penyintas_app/features/goal/data/repositories/goal_repository_impl.dart';
import 'package:penyintas_app/features/goal/domain/repositories/goal_repository.dart';
import 'package:penyintas_app/features/goal/domain/usecases/complete_goal_usecase.dart';
import 'package:penyintas_app/features/goal/domain/usecases/create_goal_usecase.dart';
import 'package:penyintas_app/features/goal/domain/usecases/delete_goal_usecase.dart';
import 'package:penyintas_app/features/goal/domain/usecases/link_transaction_usecase.dart';
import 'package:penyintas_app/features/goal/domain/usecases/load_goals_usecase.dart';
import 'package:penyintas_app/features/goal/domain/usecases/unlink_transaction_usecase.dart';
import 'package:penyintas_app/features/goal/presentation/bloc/goal_bloc.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_local_datasource.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_scheduler.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_settings_datasource.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_remote_datasource.dart';
import 'package:penyintas_app/features/bills/data/repositories/bill_repository_impl.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/bills/domain/usecases/create_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/delete_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/get_bill_reminder_settings_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/sync_bills_from_remote_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/pay_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/update_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/watch_active_bills_usecase.dart';
import 'package:penyintas_app/features/bills/presentation/bloc/bills_bloc.dart';
import 'package:penyintas_app/features/streak/data/datasources/streak_local_datasource.dart';
import 'package:penyintas_app/features/streak/data/datasources/streak_mark_remote_datasource.dart';
import 'package:penyintas_app/features/streak/data/repositories/streak_repository_impl.dart';
import 'package:penyintas_app/features/streak/domain/repositories/streak_repository.dart';
import 'package:penyintas_app/features/streak/domain/usecases/mark_today_no_spend_usecase.dart';
import 'package:penyintas_app/features/streak/domain/usecases/undo_today_no_spend_usecase.dart';
import 'package:penyintas_app/features/streak/domain/usecases/watch_streak_snapshot_usecase.dart';
import 'package:penyintas_app/features/streak/presentation/bloc/streak_bloc.dart';
import 'package:penyintas_app/features/streak/presentation/bloc/streak_event.dart';
import 'package:penyintas_app/features/survival/presentation/bloc/survival_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/transaction_list_bloc.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/create_category_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/delete_category_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_categories_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_limitable_categories_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/update_category_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/category_repository.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_local_datasource.dart';
import 'package:penyintas_app/features/transaction/data/datasources/category_remote_datasource.dart';
import 'package:penyintas_app/features/transaction/data/repositories/category_repository_impl.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/category_bloc.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_local_datasource.dart';
import 'package:penyintas_app/features/preferences/data/datasources/preferences_remote_datasource.dart';
import 'package:penyintas_app/features/preferences/data/repositories/preferences_repository_impl.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/preferences/presentation/cubit/timezone_reconciliation_cubit.dart';
import 'package:penyintas_app/core/utils/timezone_resolver.dart';

final sl = GetIt.instance;

String? _uidSekarang() => sl<FirebaseAuth>().currentUser?.uid;

/// V1 + §5.2 — SATU sumber "akhir sesi lokal" (data di LUAR Drift): logout &
/// hapus akun (`AuthBloc.onSessionEnded`) DAN sapuan ganti pemilik
/// (`DataOwnerGuard`). Sapuan baru cukup ditambah di sini (Task 29).
Future<void> _akhiriSesiLokal() async {
  // `Future.sync` di KEDUA baris: lemparan sinkron salah satunya tak boleh
  // melewatkan yang lain. `Future.wait` menunggu semua lalu melempar galat
  // pertama; `AuthBloc._endSession` dan `DataOwnerGuard` menangkapnya.
  await Future.wait<void>([
    // Notifikasi terjadwal hidup di OS — wipe database tak menjangkaunya.
    Future.sync(() => sl<NotificationRepository>().cancelAllScheduled()),
    // #281 — cache lazySingleton tak ikut tersapu; akun berikut memakai
    // pengaturan akun lama tanpa ini.
    Future.sync(() => sl<DashboardRepository>().invalidateSettingsCache()),
    // Salinan PNG share split (berisi nama teman) hidup di luar Drift (A3
    // §5.2) — disapu saat logout DAN ganti pemilik data (V1). Best-effort.
    Future.sync(() => sweepSplitShareCache()),
    // Widget layar utama masih menampilkan angka akun lama.
    Future.sync(() => sl<HomeWidgetPublisher>().clear()),
  ]);
}

/// Memancarkan sesudah tiap commit yang mengubah salah satu [tabel].
Stream<void> _perubahanTabel(
  List<ResultSetImplementation<Object?, Object?>> Function(AppDatabase db)
  tabel,
) {
  final db = sl<AppDatabase>();
  return db
      .tableUpdates(TableUpdateQuery.onAllTables(tabel(db)))
      .map<void>((_) {});
}

@visibleForTesting
Future<void> akhiriSesiLokalUntukTest() => _akhiriSesiLokal();

Future<void> init({required AppDatabase db}) async {
  _registerExternal(db);

  // ── TimezoneResolver (async singleton, RESILIENT) ─────────────────────────
  // Aset non-kritis: jika gagal load, fallback ke resolver kosong agar boot
  // tidak brick. Default Asia/Jakarta tetap jalan via caller.
  TimezoneResolver tzResolver;
  try {
    tzResolver = await TimezoneResolver.load();
  } catch (e, s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
    } catch (_) {}
    tzResolver = TimezoneResolver(
      const [],
    ); // resolver kosong → default Asia/Jakarta tetap jalan
  }
  sl.registerSingleton<TimezoneResolver>(tzResolver);

  _registerCore();
  _registerSettings();
  _initAuth();
  _initPreferences();
  _initOnboarding();
  _initTransaction();
  _initCategory(); // harus sebelum _initBudget (BudgetLimitsBloc depends on GetLimitableCategoriesUseCase)
  _initBudget();
  _initDashboard();
  _initSync();
  _initNotification();
  _initReport();
  _initSurvival();
  _initGoal();
  _initBills();
  _initStreak();
  _initChallenge();
  registerSplit(sl);
  _initAppLock();
}

void _registerExternal(AppDatabase db) {
  // ── Drift ────────────────────────────────────────────────────────────────
  sl.registerLazySingleton<AppDatabase>(() => db);

  // ── Firebase ─────────────────────────────────────────────────────────────
  sl.registerLazySingleton(() => FirebaseAuth.instance);
  sl.registerLazySingleton(() => FirebaseFirestore.instance);
  sl.registerLazySingleton(() => FirebaseStorage.instance);
  sl.registerLazySingleton(() => FirebaseMessaging.instance);
  sl.registerLazySingleton(() => FirebaseAnalytics.instance);
  sl.registerLazySingleton(() => FirebaseRemoteConfig.instance);
  sl.registerLazySingleton(
    () => FirebaseFunctions.instanceFor(region: 'asia-southeast2'),
  );
  sl.registerLazySingleton(() => FirebasePerformance.instance);

  // ── Connectivity ─────────────────────────────────────────────────────────
  sl.registerLazySingleton(() => Connectivity());
}

void _registerCore() {
  sl.registerLazySingleton<GoRouter>(() => createAppRouter());
  sl.registerLazySingleton<NetworkInfo>(() => NetworkInfoImpl(sl()));
  sl.registerLazySingleton(() => AnalyticsService(sl()));

  // A4 Konsistensi: sumber waktu yang bisa disuntik di test.
  sl.registerLazySingleton<AppClock>(() => const SystemClock());

  // K4/V4 (A3): penjaga batas akun — dicek di DALAM transaksi Drift, tepat
  // sebelum commit. Konsumen pertama: jalur K1 `split_*` transaksi.
  sl.registerLazySingleton(() => SessionGuard(db: sl(), auth: sl()));

  // Penjaga tarikan membandingkan jawaban server dengan kiriman SyncService,
  // jadi keduanya wajib memakai catatan yang sama.
  sl.registerLazySingleton(
    () => SentPaths(sessionEpoch: () => sl<AppDatabase>().sessionEpoch),
  );
  sl.registerLazySingleton(() => PullGuards(db: sl(), sent: sl()));

  sl.registerLazySingleton(
    () => OutboxWriter(
      db: sl(),
      session: sl(),
      requestFlush: () => sl<SyncService>().requestFlush(),
    ),
  );

  // V1 (A3): pemilik data — langkah pertama bootstrap.
  sl.registerLazySingleton(
    () => DataOwnerGuard(
      db: sl(),
      auth: sl(),
      onForeignDataCleared: _akhiriSesiLokal,
    ),
  );

  sl.registerLazySingleton(
    () => PendingExit(
      deletionMarker: sl(),
      db: sl(),
      currentUid: _uidSekarang,
      signOut: () async => (await sl<AuthRepository>().signOut()).isRight(),
      disableLock: () => sl<AppLockRepository>().disableLock(),
      endLocalSession: _akhiriSesiLokal,
    ),
  );
}

void _registerSettings() {
  sl.registerFactory(
    () => SettingsBloc(sl<AppDatabase>(), sl<PreferencesRepository>()),
  );
}

void _initAuth() {
  sl.registerFactory(
    () => AuthBloc(
      signIn: sl(),
      signUp: sl(),
      signOut: sl(),
      getCurrentUser: sl(),
      watchAuthState: sl(),
      wipeLocalData: sl(),
      deleteAccount: sl(),
      googleSignIn: sl(),
      sendPasswordReset: sl(),
      registerFcmToken: sl(),
      unregisterFcmToken: sl(),
      reloadUser: sl(),
      deletionMarker: sl(),
      enterDeletionWait: () => sl<AccountDeletionResolver>().enterWaiting(),
      deletionConfirmed: sl<AccountDeletionResolver>().confirmed,
      currentUid: _uidSekarang,
      onAccountDeleted: () => sl<AppLockRepository>().disableLock(),
      // Di luar Drift — wipe database tak menjangkaunya. Tanpa ini, pengingat
      // tagihan akun lama tetap berbunyi untuk akun berikutnya di device yang sama.
      onSessionEnded: _akhiriSesiLokal,
    ),
  );

  sl.registerFactory(() => EmailVerificationCubit(sl()));

  sl.registerLazySingleton(() => SignInUseCase(sl()));
  sl.registerLazySingleton(() => SignUpUseCase(sl()));
  sl.registerLazySingleton(() => SignOutUseCase(sl()));
  sl.registerLazySingleton(() => GetCurrentUserUseCase(sl()));
  sl.registerLazySingleton(() => WatchAuthStateUseCase(sl()));

  sl.registerLazySingleton(() => WipeLocalDataUseCase(sl()));
  sl.registerLazySingleton(() => DeleteAccountUseCase(sl()));
  sl.registerLazySingleton(() => SendPasswordResetUseCase(sl()));
  sl.registerLazySingleton(() => SyncUserSettingsUseCase(sl()));
  sl.registerLazySingleton(() => PushUserSettingsUseCase(sl()));
  sl.registerLazySingleton(() => SendEmailVerificationUseCase(sl()));
  sl.registerLazySingleton(() => ReloadUserUseCase(sl()));
  sl.registerLazySingleton(() => GoogleSignInUseCase(sl()));

  sl.registerLazySingleton<UserSettingsRepository>(
    () => UserSettingsRepositoryImpl(db: sl(), remote: sl()),
  );
  sl.registerLazySingleton<UserSettingsRemoteDatasource>(
    () => UserSettingsRemoteDatasourceImpl(auth: sl(), firestore: sl()),
  );

  sl.registerLazySingleton<PreferencesRemoteDatasource>(
    () => PreferencesRemoteDatasourceImpl(auth: sl(), firestore: sl()),
  );
  sl.registerLazySingleton<PreferencesLocalDatasource>(
    () => PreferencesLocalDatasourceImpl(sl<AppDatabase>()),
  );
  sl.registerLazySingleton<PreferencesRepository>(
    () => PreferencesRepositoryImpl(local: sl(), remote: sl(), session: sl()),
  );

  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(
      remoteDataSource: sl(),
      deletionMarker: sl(),
      currentUid: _uidSekarang,
    ),
  );
  sl.registerLazySingleton<AccountDeletionMarker>(
    () => AccountDeletionMarkerImpl(SharedPreferencesAsync()),
  );
  sl.registerLazySingleton(
    () => AccountDeletionResolver(
      marker: sl(),
      repository: sl(),
      currentUid: _uidSekarang,
      uidChanges: sl<FirebaseAuth>().authStateChanges().map((u) => u?.uid),
      connectivityChanges: sl<Connectivity>().onConnectivityChanged,
      protectLocalData: () => sl<StreakLocalDatasource>().markAllUnsynced(),
      // Keduanya tertahan selama penanda ada.
      onReleased: (uid) {
        unawaited(sl<SyncService>().requestFlush());
        unawaited(sl<NotificationRepository>().registerToken(uid));
      },
    ),
  );

  sl.registerLazySingleton<AuthRemoteDataSource>(
    () => AuthRemoteDataSourceImpl(
      auth: sl(),
      firestore: sl(),
      functions: sl(),
      googleSignInService: sl(),
    ),
  );

  sl.registerLazySingleton(() => GoogleSignInService());
}

void _initOnboarding() {
  sl.registerFactory(
    () => OnboardingBloc(
      saveBudgetSettings: sl(),
      calculateDailyBudget: sl(),
      analyticsService: sl(),
      pushUserSettings: sl(),
    ),
  );

  sl.registerFactory(
    () => OnboardingDraftCubit(
      loadDraft: sl(),
      saveDraft: sl(),
      clearDraft: sl(),
    ),
  );

  sl.registerFactory(
    () => ProfileSetupCubit(
      repo: sl(),
      tz: sl(),
      initialName: sl<FirebaseAuth>().currentUser?.displayName,
    ),
  );

  sl.registerFactory(() => ProfileEditCubit(repo: sl(), tz: sl()));
  sl.registerFactory(() => ProfileSummaryCubit(sl()));

  sl.registerLazySingleton(() => CalculateDailyBudgetUseCase());

  // #247: repository onboarding kini hanya partial-draft.
  sl.registerLazySingleton<OnboardingRepository>(
    () => OnboardingRepositoryImpl(localDataSource: sl()),
  );

  // #242: usecase draft.
  sl.registerLazySingleton(() => LoadPartialOnboardingUseCase(sl()));
  sl.registerLazySingleton(() => SavePartialOnboardingUseCase(sl()));
  sl.registerLazySingleton(() => ClearPartialOnboardingUseCase(sl()));

  sl.registerLazySingleton<OnboardingLocalDataSource>(
    () => OnboardingLocalDataSourceImpl(sl()),
  );
  sl.registerLazySingleton<OnboardingGuard>(
    () => OnboardingGuard(onboardingDs: sl(), prefsRepo: sl(), gate: sl()),
  );
  sl.registerLazySingleton<OnboardingGate>(
    () => OnboardingGate(
      budgetRepository: sl(),
      onboardingDs: sl(),
      prefsRepo: sl(),
      session: sl(),
    ),
  );
  // D2/Temuan 1: gerbang bootstrap ber-memo per-sesi, dipakai bersama splash
  // (cold-start) DAN _redirect (fresh-login/deep-link). onComplete me-reset cache
  // guard agar pembaca berikutnya melihat state ter-bootstrap, lalu melepas
  // kesimpulan streak dan tantangan yang ditunda.
  sl.registerLazySingleton(
    () => BootstrapCoordinator(
      authRepository: sl(),
      syncUserSettings: sl(),
      gate: sl(),
      goalRepository: sl(),
      billRepository: sl(),
      billReminderScheduler: sl(),
      billReminderSettings: sl(),
      streakRepository: sl(),
      challengeRepository: sl(),
      splitRepository: sl(),
      categoryRepository: sl(),
      budgetRepository: sl(),
      connectivityChanges: sl<NetworkInfo>().onConnectivityChanged,
      dataOwner: sl(),
      session: sl(),
      onComplete: () {
        sl<OnboardingGuard>().resetCache();
        // Riwayat penanda baru saja tiba dari Firestore — lepaskan state
        // `restoring` StreakBloc dan hitung ulang dengan data lengkap.
        sl<StreakBloc>().add(StreakRefreshed());
        sl<ChallengeBloc>().add(const ChallengeBootstrapCompleted());
      },
    ),
  );
}

void _initTransaction() {
  sl.registerFactory(
    () => AddTransactionBloc(addTransaction: sl(), getCategories: sl()),
  );
  sl.registerFactory(
    () => TransactionListBloc(
      getTransactions: sl(),
      deleteTransaction: sl(),
      transactionRepository: sl(),
    ),
  );

  sl.registerLazySingleton(() => FixedExpenseGate(sl()));
  sl.registerLazySingleton(() => AddTransactionUseCase(sl(), sl()));
  sl.registerLazySingleton(() => GetTransactionsUseCase(sl()));
  sl.registerLazySingleton(() => WatchTodayTransactionsUseCase(sl()));
  sl.registerLazySingleton(() => DeleteTransactionUseCase(sl()));
  sl.registerLazySingleton(() => UpdateTransactionUseCase(sl()));

  sl.registerLazySingleton<TransactionRepository>(
    () => TransactionRepositoryImpl(
      localDataSource: sl(),
      outbox: sl(),
      // K1 (A3) — jalur `split_*` mengantre lalu memicu satu putaran sync,
      // berpenjaga sesi (V4).
      requestFlush: () => sl<SyncService>().requestFlush(),
      session: sl(),
    ),
  );

  sl.registerLazySingleton<TransactionLocalDataSource>(
    () => TransactionLocalDataSourceImpl(sl()),
  );
  sl.registerLazySingleton<TransactionRemoteDataSource>(
    () => TransactionRemoteDataSourceImpl(auth: sl(), firestore: sl()),
  );
}

void _initSync() {
  sl.registerLazySingleton(
    () => SyncService(
      db: sl(),
      networkInfo: sl(),
      auth: sl(),
      firestore: sl(),
      isHeld: sl<AccountDeletionMarker>().isHeld,
      sentPaths: sl(),
    ),
  );
  sl.registerLazySingleton(
    () => UnsentChanges(
      sync: sl(),
      sources: [
        transactionUnsentSource(sl(), sl()),
        streakUnsentSource(sl(), sl()),
        challengeUnsentSource(sl(), sl()),
        ProfileUnsentSource(local: sl(), remote: sl(), session: sl()),
      ],
    ),
  );
}

void _initCategory() {
  sl.registerLazySingleton(() => GetCategoriesUseCase(sl()));
  sl.registerLazySingleton(() => GetLimitableCategoriesUseCase(sl()));
  sl.registerLazySingleton(() => CreateCategoryUseCase(sl()));
  sl.registerLazySingleton(() => UpdateCategoryUseCase(sl()));
  sl.registerLazySingleton(() => DeleteCategoryUseCase(sl()));

  sl.registerFactory(
    () => CategoryBloc(
      getCategories: sl(),
      createCategory: sl(),
      updateCategory: sl(),
      deleteCategory: sl(),
      categoryChanges: _perubahanTabel((db) => [db.categories]),
    ),
  );

  sl.registerLazySingleton<CategoryRepository>(
    () => CategoryRepositoryImpl(
      local: sl(),
      remote: sl(),
      networkInfo: sl(),
      outbox: sl(),
      session: sl(),
      guards: sl(),
    ),
  );
  sl.registerLazySingleton<CategoryLocalDatasource>(
    () => CategoryLocalDatasourceImpl(sl()),
  );
  sl.registerLazySingleton<CategoryRemoteDatasource>(
    () => CategoryRemoteDatasourceImpl(firestore: sl()),
  );
}

void _initBudget() {
  sl.registerFactory(
    () => BudgetSettingsBloc(
      getBudgetSettings: sl(),
      saveBudgetSettings: sl(),
      dashboardRepository: sl(),
    ),
  );
  sl.registerLazySingleton(
    () => BudgetLimitsBloc(
      getBudgetSettings: sl(),
      getBudgetLimits: sl(),
      saveBudgetLimit: sl(),
      deleteBudgetLimit: sl(),
      getBudgetOverview: sl(),
      transactionRepository: sl(),
      getLimitableCategories: sl(),
      limitChanges: _perubahanTabel((db) => [db.budgetLimits, db.categories]),
    ),
  );

  sl.registerLazySingleton(() => GetBudgetSettingsUseCase(sl()));
  sl.registerLazySingleton(() => SaveBudgetSettingsUseCase(sl()));
  sl.registerLazySingleton(() => GetBudgetLimitsUseCase(sl()));
  sl.registerLazySingleton(() => SaveBudgetLimitUseCase(sl()));
  sl.registerLazySingleton(() => DeleteBudgetLimitUseCase(sl()));
  sl.registerLazySingleton<GetBudgetOverviewUseCase>(
    () => const GetBudgetOverviewUseCase(),
  );

  sl.registerLazySingleton<BudgetRepository>(
    () => BudgetRepositoryImpl(
      local: sl(),
      remote: sl(),
      outbox: sl(),
      session: sl(),
      networkInfo: sl(),
      guards: sl(),
    ),
  );
  sl.registerLazySingleton<BudgetLocalDatasource>(
    () => BudgetLocalDatasourceImpl(sl()),
  );
  sl.registerLazySingleton<BudgetRemoteDatasource>(
    () => BudgetRemoteDatasourceImpl(auth: sl(), firestore: sl()),
  );
}

void _initDashboard() {
  // lazySingleton — instance yang sama dipakai di DashboardPage dan router.
  // registerFactory akan membuat instance baru setiap pageBuilder dipanggil
  // (mis. saat context.push), yang menyebabkan state reset ke DashboardInitial
  // dan loading indicator muncul saat kembali ke dashboard.
  sl.registerLazySingleton(
    () => DashboardBloc(getDashboard: sl(), homeWidget: sl()),
  );
  sl.registerLazySingleton(
    () => HomeWidgetPublisher(isSealed: () => sl<AppDatabase>().sessionSealed),
  );

  sl.registerLazySingleton(() => GetDashboardUseCase(sl()));
  sl.registerLazySingleton(() => const CalculateDaysToLiveUseCase());

  sl.registerLazySingleton<DashboardRepository>(
    () => DashboardRepositoryImpl(
      transactionRepository: sl(),
      budgetRepository: sl(),
      billRepository: sl(),
      calculateDtl: sl(),
    ),
  );
}

void _initReport() {
  sl.registerFactory(
    () => ReportBloc(getMonthlyReport: sl(), getAiInsight: sl()),
  );

  sl.registerLazySingleton(() => GetMonthlyReportUseCase(sl()));
  sl.registerLazySingleton(() => GetAiInsightUseCase(sl()));

  sl.registerLazySingleton<ReportRepository>(
    () => ReportRepositoryImpl(local: sl(), remote: sl(), db: sl()),
  );

  sl.registerLazySingleton<ReportLocalDatasource>(
    () => ReportLocalDatasourceImpl(sl()),
  );
  sl.registerLazySingleton<ReportRemoteDatasource>(
    () => ReportRemoteDatasourceImpl(
      functions: sl(),
      firestore: sl(),
      auth: sl(),
    ),
  );
}

void _initNotification() {
  sl.registerFactory(
    () => NotificationBloc(
      requestPermission: sl(),
      registerToken: sl(),
      setPushPreference: sl(),
      scheduler: sl(),
      messaging: sl(),
      auth: sl(),
      local: sl(),
      launchHolder: sl(),
      db: sl(),
    ),
  );

  sl.registerLazySingleton(() => RequestPermissionUseCase(sl()));
  sl.registerLazySingleton(() => RegisterFcmTokenUseCase(sl()));
  sl.registerLazySingleton(() => UnregisterFcmTokenUseCase(sl()));
  sl.registerLazySingleton(() => SetPushPreferenceUseCase(sl()));
  sl.registerLazySingleton(() => ScheduleDailyReminderUseCase(sl()));
  sl.registerLazySingleton(() => CancelDailyReminderUseCase(sl()));

  sl.registerLazySingleton(() => NotificationLaunchHolder());

  // SATU PINTU penjadwalan pengingat harian — dilewati `_onInit` (tiap cold
  // start), `_onSchedule`, `_onCancel`, dan `StreakBloc` sesudah
  // penandaan/undo.
  sl.registerLazySingleton(
    () => DailyReminderScheduler(
      local: sl(),
      streak: sl(),
      db: sl(),
      clock: sl(),
    ),
  );

  sl.registerLazySingleton<NotificationRepository>(
    () => NotificationRepositoryImpl(
      local: sl(),
      remote: sl(),
      owner: sl(),
      currentUid: _uidSekarang,
      isHeld: sl<AccountDeletionMarker>().isHeld,
      push: sl(),
      outbox: sl(),
      session: sl(),
    ),
  );
  sl.registerLazySingleton<PushPreferenceLocalDatasource>(
    () => PushPreferenceLocalDatasourceImpl(sl()),
  );
  sl.registerLazySingleton(
    () => PendingTokenRelease(
      repository: sl(),
      owner: sl(),
      connectivityChanges: sl<Connectivity>().onConnectivityChanged,
      uidChanges: sl<FirebaseAuth>().authStateChanges().map((u) => u?.uid),
      currentUid: _uidSekarang,
    ),
  );
  sl.registerLazySingleton<TokenOwnerStore>(
    () => TokenOwnerStoreImpl(SharedPreferencesAsync()),
  );

  sl.registerLazySingleton<NotificationLocalDatasource>(
    () => NotificationLocalDatasourceImpl(sl()),
  );
  sl.registerLazySingleton<NotificationRemoteDatasource>(
    () => NotificationRemoteDatasourceImpl(messaging: sl(), firestore: sl()),
  );
}

void _initGoal() {
  // Singleton — instance yang sama dipakai di GoalListPage, GoalDetailPage,
  // dan dipicu reload dari Dashboard/TransactionList/Profile setelah save
  sl.registerLazySingleton(
    () => GoalBloc(
      loadGoals: sl(),
      createGoal: sl(),
      linkTransaction: sl(),
      unlinkTransaction: sl(),
      completeGoal: sl(),
      deleteGoal: sl(),
    ),
  );

  sl.registerLazySingleton(() => LoadGoalsUseCase(sl()));
  sl.registerLazySingleton(() => CreateGoalUseCase(sl()));
  sl.registerLazySingleton(() => LinkTransactionUseCase(sl()));
  sl.registerLazySingleton(() => UnlinkTransactionUseCase(sl()));
  sl.registerLazySingleton(() => CompleteGoalUseCase(sl()));
  sl.registerLazySingleton(() => DeleteGoalUseCase(sl()));

  sl.registerLazySingleton<GoalRepository>(
    () => GoalRepositoryImpl(
      local: sl(),
      remote: sl(),
      networkInfo: sl(),
      outbox: sl(),
      session: sl(),
    ),
  );

  sl.registerLazySingleton<GoalLocalDatasource>(
    () => GoalLocalDatasourceImpl(sl()),
  );

  sl.registerLazySingleton<GoalRemoteDatasource>(
    () => GoalRemoteDatasourceImpl(auth: sl(), firestore: sl()),
  );
}

void _initBills() {
  // Singleton — instance yang sama dipakai di seluruh layar Tagihan
  // (mirror pola GoalBloc di _initGoal).
  sl.registerLazySingleton(
    () => BillsBloc(
      watchActiveBills: sl(),
      createBill: sl(),
      updateBill: sl(),
      deleteBill: sl(),
      billRepository: sl(),
      payBill: sl(),
      reminderScheduler: sl(),
      reminderSettings: sl(),
    ),
  );

  sl.registerLazySingleton(() => CreateBillUseCase(sl()));
  sl.registerLazySingleton(() => UpdateBillUseCase(sl()));
  sl.registerLazySingleton(() => PayBillUseCase(sl(), sl()));
  sl.registerLazySingleton(() => DeleteBillUseCase(sl()));
  sl.registerLazySingleton(() => WatchActiveBillsUseCase(sl()));
  sl.registerLazySingleton(() => SyncBillsFromRemoteUseCase(sl()));
  // Dibaca form tagihan untuk menampilkan NILAI bawaan global di chip
  // "Bawaan aplikasi" — lewat domain, bukan datasource langsung (spec §6.5).
  sl.registerLazySingleton(() => GetBillReminderSettingsUseCase(sl()));

  sl.registerLazySingleton<BillRepository>(
    () => BillRepositoryImpl(
      local: sl(),
      transactions: sl(),
      remote: sl(),
      networkInfo: sl(),
      outbox: sl(),
      session: sl(),
    ),
  );

  sl.registerLazySingleton<BillLocalDatasource>(
    () => BillLocalDatasourceImpl(sl()),
  );

  sl.registerLazySingleton<BillRemoteDatasource>(
    () => BillRemoteDatasourceImpl(auth: sl(), firestore: sl()),
  );

  // Penjadwal pengingat tagihan — dipicu bootstrap/BillsBloc/setting global
  // (Task 6.2, lihat BootstrapCoordinator & BillReminderSettingsDatasource).
  sl.registerLazySingleton<BillReminderScheduler>(
    () => BillReminderSchedulerImpl(sl()),
  );

  // Baca/tulis setting pengingat tagihan global + titik picu rescheduleAll
  // saat setting berubah (Task 6.2). Belum ada pemanggil UI utk
  // updateBillReminderSettings — lihat catatan di file datasource-nya.
  sl.registerLazySingleton<BillReminderSettingsDatasource>(
    () => BillReminderSettingsDatasourceImpl(sl(), sl(), sl()),
  );
}

void _initStreak() {
  // Repository singleton — stream snapshot dipakai bersama halaman
  // /consistency, tile bento, kartu sore, dan DailyReminderScheduler.
  sl.registerLazySingleton<StreakRepository>(
    () => StreakRepositoryImpl(
      local: sl(),
      remote: sl(),
      network: sl(),
      requestFlush: () => sl<SyncService>().requestFlush(),
      clock: sl(),
      session: sl(),
    ),
  );
  sl.registerLazySingleton<StreakLocalDatasource>(
    () => StreakLocalDatasourceImpl(sl()),
  );
  sl.registerLazySingleton<StreakMarkRemoteDatasource>(
    () => StreakMarkRemoteDatasourceImpl(auth: sl(), firestore: sl()),
  );
  sl.registerLazySingleton(() => WatchStreakSnapshotUseCase(sl()));
  sl.registerLazySingleton(() => MarkTodayNoSpendUseCase(sl()));
  sl.registerLazySingleton(() => UndoTodayNoSpendUseCase(sl()));
  // Singleton app-scoped: dipakai bersama halaman /consistency, tile bento,
  // dan kartu sore. Route memasangnya dengan BlocProvider.value — JANGAN
  // `create:`, itu membuat provider mengklaim lifecycle dan meng-close
  // singleton ini untuk sisa umur proses.
  sl.registerLazySingleton(
    () => StreakBloc(
      watchSnapshot: sl(),
      markToday: sl(),
      undoToday: sl(),
      repository: sl(),
      clock: sl(),
      isBootstrapDone: () => sl<BootstrapCoordinator>().isDone,
      // Hari yang jadi aman harus mendiamkan pengingat harian; undo harus
      // menghidupkannya lagi. `sl<...>()` ditunda sampai callback dipanggil
      // agar tak ada ketergantungan urutan registrasi antar-fitur.
      onDaySafetyChanged: () => sl<DailyReminderScheduler>().reschedule(),
    ),
  );
}

/// A4 Fase 2 — Tantangan Mingguan. Bentuknya meniru [_initStreak]: repository
/// singleton, tiga datasource, satu port, usecase, lalu BLoC.
void _initChallenge() {
  sl.registerLazySingleton<ChallengeLocalDatasource>(
    () => ChallengeLocalDatasourceImpl(sl()),
  );
  sl.registerLazySingleton<ChallengeRemoteDatasource>(
    () => ChallengeRemoteDatasourceImpl(sl()),
  );
  // Datasource sakelar milik fitur — bukan `SettingsLocalDatasource` bersama
  // (kelas itu tak pernah ada di repo ini). Preseden persisnya
  // `BillReminderSettingsDatasource`.
  sl.registerLazySingleton<ChallengeSettingsDatasource>(
    () => ChallengeSettingsDatasourceImpl(sl()),
  );
  // S2 — SATU-SATUNYA titik tempat fitur ini kenal dashboard & survival.
  sl.registerLazySingleton<ChallengeEnvironmentPort>(
    () => ChallengeEnvironmentPortImpl(
      dashboardRepo: sl(),
      getSurvivalMode: sl(),
    ),
  );
  // Repository singleton — stream `watchInputs` dipakai bersama tile dashboard
  // dan halaman /challenge lewat BLoC yang sama.
  //
  // `getLimitable` WAJIB: `getCandidates` menyaring kandidat ke kategori yang
  // benar-benar bisa diberi batas anggaran (T3). `settings` WAJIB: sakelar
  // adalah stream keempat `watchInputs` (S-B).
  sl.registerLazySingleton<ChallengeRepository>(
    () => ChallengeRepositoryImpl(
      local: sl(),
      remote: sl(),
      network: sl(),
      requestFlush: () => sl<SyncService>().requestFlush(),
      clock: sl(),
      getLimitable: sl(),
      settings: sl(),
      session: sl(),
    ),
  );

  sl.registerLazySingleton(() => WatchChallengeSnapshot(sl()));
  sl.registerLazySingleton(
    () => EnsureAndResolveChallenge(
      repo: sl(),
      local: sl(),
      getLimitable: sl(),
      env: sl(),
      settings: sl(),
      clock: sl(),
    ),
  );
  sl.registerLazySingleton(
    () => ChangeChallengeCategory(repo: sl(), local: sl(), clock: sl()),
  );
  sl.registerLazySingleton(
    () => SkipChallengeWeek(repo: sl(), local: sl(), clock: sl()),
  );
  sl.registerLazySingleton(
    () => SetChallengeEnabled(
      repo: sl(),
      local: sl(),
      settings: sl(),
      clock: sl(),
    ),
  );
  sl.registerLazySingleton(() => MarkChallengeResultSeen(repo: sl()));

  // Singleton app-scoped: tile dashboard (Task 17) dan halaman /challenge
  // (Task 16) berbagi instans yang sama — pola `StreakBloc`. Route memasangnya
  // dengan BlocProvider.value; JANGAN `create:`, itu membuat provider
  // mengklaim lifecycle dan meng-close singleton ini untuk sisa umur proses.
  sl.registerLazySingleton(
    () => ChallengeBloc(
      watchInputs: sl(),
      ensure: sl(),
      changeCategory: sl(),
      skipWeek: sl(),
      setEnabled: sl(),
      markResultSeen: sl(),
      clock: sl(),
      isBootstrapDone: () => sl<BootstrapCoordinator>().isDone,
    ),
  );
}

void _initPreferences() {
  // F-D6: lazySingleton — satu instance selama sesi agar _snoozedTz tidak hilang
  // dan check() tidak mengulang dari nol tiap remount dashboard (NoTransitionPage
  // bisa rebuild). BlocProvider.value di dashboard route TAK menutup cubit ini saat
  // route di-pop → snooze tetap dihormati lintas-remount.
  sl.registerLazySingleton(
    () => TimezoneReconciliationCubit(
      repo: sl<PreferencesRepository>(),
      tz: sl<TimezoneResolver>(),
      getDeviceTimezone: () async =>
          (await FlutterTimezone.getLocalTimezone()).identifier,
    ),
  );
}

void _initSurvival() {
  // Singleton — tips ter-cache in-memory selama sesi, persist antar navigasi.
  // uidChanges: reset cache saat ganti akun/logout (#152).
  sl.registerLazySingleton(
    () => SurvivalBloc(
      getSurvivalMode: sl(),
      getSurvivalTips: sl(),
      recordActivated: sl(),
      clearActivated: sl(),
      uidChanges: sl<FirebaseAuth>().authStateChanges().map((u) => u?.uid),
    ),
  );

  sl.registerLazySingleton(() => GetSurvivalModeUseCase(sl()));
  sl.registerLazySingleton(() => GetSurvivalTipsUseCase(sl()));
  sl.registerLazySingleton(() => RecordSurvivalActivatedUseCase(sl()));
  sl.registerLazySingleton(() => ClearSurvivalActivatedUseCase(sl()));

  sl.registerLazySingleton<SurvivalRepository>(
    () => SurvivalRepositoryImpl(local: sl(), remote: sl()),
  );

  sl.registerLazySingleton<SurvivalLocalDatasource>(
    () => SurvivalLocalDatasourceImpl(sl()),
  );
  sl.registerLazySingleton<SurvivalRemoteDatasource>(
    () => SurvivalRemoteDatasourceImpl(functions: sl()),
  );
}

void _initAppLock() {
  // External
  sl.registerLazySingleton(() => const FlutterSecureStorage());
  sl.registerLazySingleton(() => LocalAuthentication());

  // Datasources
  sl.registerLazySingleton<AppLockSecureStore>(
    () => AppLockSecureStoreImpl(sl<FlutterSecureStorage>()),
  );
  sl.registerLazySingleton<BiometricDataSource>(
    () => BiometricDataSourceImpl(sl<LocalAuthentication>()),
  );

  // Repository — device-local murni, tak menyentuh Firestore.
  sl.registerLazySingleton<AppLockRepository>(
    () => AppLockRepositoryImpl(store: sl(), biometric: sl()),
  );

  // Cubit — SINGLETON app-scoped (bukan factory). AppLockGate (Task 13) dan
  // halaman Settings (Task 16) WAJIB melihat instance yang SAMA: kalau tidak,
  // onSettingsChanged() akan menyegarkan cubit lain, bukan cubit yang dipakai
  // Gate untuk menegakkan lock — celah keamanan senyap. Disuntik uid/clock
  // agar tetap unit-testable tanpa bergantung langsung pada FirebaseAuth.
  sl.registerLazySingleton(
    () => AppLockCubit(
      repo: sl<AppLockRepository>(),
      currentUid: () => sl<FirebaseAuth>().currentUser?.uid,
      uidChanges: sl<FirebaseAuth>().authStateChanges().map((u) => u?.uid),
    ),
  );
}
