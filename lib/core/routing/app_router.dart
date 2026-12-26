import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:penyintas_app/core/di/injection_container.dart';
import 'package:penyintas_app/core/error/tanpa_isi.dart';
import 'package:penyintas_app/core/routing/bootstrap_coordinator.dart';
import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/core/routing/onboarding_guard.dart';
import 'package:penyintas_app/core/routing/onboarding_status.dart';
import 'package:penyintas_app/core/routing/go_router_refresh_stream.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/auth/presentation/widgets/delete_account_sheet.dart';
import 'package:penyintas_app/features/auth/presentation/widgets/logout_pending_guard.dart';
import 'package:penyintas_app/features/onboarding/presentation/pages/data_pending_page.dart';
import 'package:penyintas_app/features/challenge/presentation/bloc/challenge_bloc.dart';
import 'package:penyintas_app/features/challenge/presentation/bloc/challenge_event.dart';
import 'package:penyintas_app/features/challenge/presentation/pages/challenge_page.dart';
import 'package:penyintas_app/features/auth/data/services/account_deletion_resolver.dart';
import 'package:penyintas_app/features/auth/presentation/pages/account_deletion_pending_page.dart';
import 'package:penyintas_app/features/auth/presentation/pages/login_page.dart';
import 'package:penyintas_app/features/auth/presentation/pages/register_page.dart';
import 'package:penyintas_app/features/auth/presentation/pages/splash_page.dart';
import 'package:penyintas_app/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:penyintas_app/features/onboarding/presentation/cubit/onboarding_draft_cubit.dart';
import 'package:penyintas_app/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:penyintas_app/features/dashboard/presentation/bloc/dashboard_bloc.dart';
import 'package:penyintas_app/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:penyintas_app/features/streak/presentation/bloc/streak_bloc.dart';
import 'package:penyintas_app/features/streak/presentation/bloc/streak_event.dart';
import 'package:penyintas_app/features/streak/presentation/pages/consistency_page.dart';
import 'package:penyintas_app/features/survival/presentation/bloc/survival_bloc.dart';
import 'package:penyintas_app/features/survival/presentation/pages/survival_tips_page.dart';
import 'package:penyintas_app/features/report/presentation/bloc/report_bloc.dart';
import 'package:penyintas_app/features/report/presentation/bloc/report_event.dart';
import 'package:penyintas_app/features/report/presentation/pages/report_page.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/transaction_list_bloc.dart';
import 'package:penyintas_app/features/settings/presentation/pages/settings_page.dart';
import 'package:penyintas_app/features/goal/domain/entities/goal_entity.dart';
import 'package:penyintas_app/features/goal/presentation/bloc/goal_bloc.dart';
import 'package:penyintas_app/features/goal/presentation/pages/goal_detail_page.dart';
import 'package:penyintas_app/features/goal/presentation/pages/goal_list_page.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/presentation/bloc/bills_bloc.dart';
import 'package:penyintas_app/features/bills/presentation/pages/bill_form_page.dart';
import 'package:penyintas_app/features/bills/presentation/pages/bills_list_page.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_detail_bloc.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';
import 'package:penyintas_app/features/split/presentation/pages/split_detail_page.dart';
import 'package:penyintas_app/features/split/presentation/pages/split_editor_page.dart';
import 'package:penyintas_app/features/split/presentation/pages/split_list_page.dart';
import 'package:penyintas_app/features/profile/presentation/pages/saya_page.dart';
import 'package:penyintas_app/features/profile/presentation/pages/profile_edit_page.dart';
import 'package:penyintas_app/features/transaction/presentation/pages/transaction_list_page.dart';
import 'package:penyintas_app/features/budget/presentation/bloc/budget_limits_bloc.dart';
import 'package:penyintas_app/features/budget/presentation/bloc/budget_settings_bloc.dart';
import 'package:penyintas_app/features/budget/presentation/pages/budget_edit_settings_page.dart';
import 'package:penyintas_app/features/budget/presentation/pages/budget_overview_page.dart';
import 'package:penyintas_app/features/budget/presentation/pages/manage_categories_page.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/category_bloc.dart';
import 'package:penyintas_app/features/onboarding/presentation/cubit/profile_setup_cubit.dart';
import 'package:penyintas_app/features/onboarding/presentation/pages/profile_leg_page.dart';
import 'package:penyintas_app/features/preferences/presentation/cubit/timezone_reconciliation_cubit.dart';

/// Gate dan penentu hapus akun ikut didengar supaya kedua layar tunggu
/// berpindah sendiri begitu jawaban server tiba, juga yang terlambat.
@visibleForTesting
Listenable pemicuRouter(Stream<Object?> auth) => Listenable.merge([
  GoRouterRefreshStream(auth),
  sl<OnboardingGate>(),
  sl<AccountDeletionResolver>(),
]);

GoRouter createAppRouter() => GoRouter(
  initialLocation: '/splash',
  refreshListenable: pemicuRouter(FirebaseAuth.instance.authStateChanges()),
  redirect: _redirect,
  routes: [
    GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
    GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterPage(),
    ),
    GoRoute(
      path: dataPendingRoute,
      builder: (context, state) => DataPendingPage(
        onRetry: sl<BootstrapCoordinator>().retry,
        onSignOut: _keluarDariLayarTunggu,
      ),
    ),
    GoRoute(
      path: deletionPendingRoute,
      builder: (context, state) => AccountDeletionPendingPage(
        resolver: sl<AccountDeletionResolver>(),
        onRetryDelete: bukaHapusAkun,
      ),
    ),
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => sl<OnboardingBloc>()),
          BlocProvider(create: (_) => sl<OnboardingDraftCubit>()),
        ],
        child: const OnboardingPage(),
      ),
    ),
    GoRoute(
      path: '/profile-setup',
      builder: (context, state) => BlocProvider(
        create: (_) => sl<ProfileSetupCubit>(),
        child: const ProfileLegPage(),
      ),
    ),
    GoRoute(
      path: '/dashboard',
      pageBuilder: (context, state) => NoTransitionPage(
        key: state.pageKey,
        child: MultiBlocProvider(
          providers: [
            // .value — jangan close singleton saat route di-pop/replace
            BlocProvider.value(value: sl<DashboardBloc>()),
            BlocProvider.value(value: sl<SurvivalBloc>()),
            BlocProvider.value(
              value: sl<BudgetLimitsBloc>()..add(const LoadBudgetLimits()),
            ),
            // F-D6: lazySingleton — .value agar snooze tetap hidup lintas-remount
            BlocProvider.value(value: sl<TimezoneReconciliationCubit>()),
            // Task 7.1: tile Tagihan butuh BillsBloc di scope dashboard.
            // Aman di-dispatch ulang tiap masuk route — handler BillsSubscribed
            // pakai transformer restartable() (subscription lama dibatalkan).
            BlocProvider.value(
              value: sl<BillsBloc>()..add(const BillsSubscribed()),
            ),
            // Task 12: tile & kartu sore butuh StreakBloc di scope dashboard.
            // Aman di-dispatch ulang tiap masuk route — StreakSubscribed
            // pakai transformer restartable() (langganan lama dibatalkan).
            BlocProvider.value(
              value: sl<StreakBloc>()..add(StreakSubscribed()),
            ),
            // Task 17: tile Tantangan butuh ChallengeBloc di scope dashboard.
            // Singleton yang sama dipakai halaman /challenge — pola persis
            // StreakBloc di atas. Aman di-dispatch ulang tiap masuk route —
            // ChallengeStarted pakai transformer restartable() (M4,
            // langganan lama dibatalkan, lihat challenge_bloc.dart).
            BlocProvider.value(
              value: sl<ChallengeBloc>()..add(const ChallengeStarted()),
            ),
          ],
          child: const DashboardPage(),
        ),
      ),
    ),
    GoRoute(
      path: '/survival/tips',
      builder: (context, state) => BlocProvider.value(
        value: sl<SurvivalBloc>(),
        child: const SurvivalTipsPage(),
      ),
    ),
    GoRoute(
      path: '/consistency',
      builder: (context, state) => MultiBlocProvider(
        providers: [
          // .value — StreakBloc singleton, jangan di-close saat route di-pop.
          BlocProvider.value(value: sl<StreakBloc>()..add(StreakSubscribed())),
          BlocProvider.value(value: sl<SurvivalBloc>()),
        ],
        child: const ConsistencyPage(),
      ),
    ),
    GoRoute(
      path: '/challenge',
      // Task 16 — pola persis `/consistency` di atas: bloc singleton lewat
      // `.value` (jangan close saat route di-pop/replace), event yang
      // dipasang `restartable()` (M4, Task 13) aman di-dispatch ulang tiap
      // masuk rute — langganan lama otomatis dibatalkan.
      builder: (context, state) => BlocProvider.value(
        value: sl<ChallengeBloc>()..add(const ChallengeStarted()),
        child: const ChallengePage(),
      ),
    ),
    GoRoute(
      path: '/transactions',
      pageBuilder: (context, state) {
        final now = DateTime.now();
        return NoTransitionPage(
          key: state.pageKey,
          child: BlocProvider(
            create: (_) => sl<TransactionListBloc>()
              ..add(
                LoadTransactions(
                  from: DateTime(now.year, now.month, 1),
                  to: now,
                ),
              ),
            child: const TransactionListPage(),
          ),
        );
      },
    ),
    GoRoute(
      path: '/goals',
      pageBuilder: (context, state) => NoTransitionPage(
        key: state.pageKey,
        // BlocProvider.value karena GoalBloc adalah singleton — jangan di-close
        // saat route di-pop agar state tetap hidup untuk reload cross-route
        child: BlocProvider.value(
          value: sl<GoalBloc>(),
          child: const GoalListPage(),
        ),
      ),
      routes: [
        GoRoute(
          path: ':id',
          builder: (context, state) {
            final goal = state.extra as GoalEntity;
            return BlocProvider.value(
              value: sl<GoalBloc>(),
              child: GoalDetailPage(goal: goal),
            );
          },
        ),
      ],
    ),
    buildBillsRoute(),
    buildSplitRoute(),
    GoRoute(
      path: '/budget',
      pageBuilder: (context, state) => NoTransitionPage(
        key: state.pageKey,
        child: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) =>
                  sl<BudgetSettingsBloc>()..add(const LoadBudgetSettings()),
            ),
            BlocProvider.value(
              value: sl<BudgetLimitsBloc>()..add(const LoadBudgetLimits()),
            ),
          ],
          child: const BudgetOverviewPage(),
        ),
      ),
      routes: [
        GoRoute(
          path: 'edit-settings',
          pageBuilder: (context, state) => MaterialPage(
            key: state.pageKey,
            child: BlocProvider(
              create: (_) =>
                  sl<BudgetSettingsBloc>()..add(const LoadBudgetSettings()),
              child: const BudgetEditSettingsPage(),
            ),
          ),
        ),
        GoRoute(
          path: 'categories',
          builder: (context, state) => BlocProvider(
            create: (_) => sl<CategoryBloc>()..add(const LoadCategories()),
            child: const ManageCategoriesPage(),
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/report',
      pageBuilder: (context, state) => NoTransitionPage(
        key: state.pageKey,
        child: BlocProvider(
          create: (_) => sl<ReportBloc>()..add(LoadReport(DateTime.now())),
          child: const ReportPage(),
        ),
      ),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsPage(),
    ),
    GoRoute(
      path: '/profile',
      pageBuilder: (context, state) =>
          NoTransitionPage(key: state.pageKey, child: const SayaPage()),
    ),
    GoRoute(
      path: '/profile/edit',
      builder: (context, state) => const ProfileEditPage(),
    ),
  ],
);

/// Invalidasi cache onboarding agar `_redirect` query DB ulang.
/// Dipanggil SplashPage setelah sync menulis nilai baru ke Drift (#192).
/// Masih dipakai onboarding_page.dart & profile_leg_page.dart.
void resetOnboardingCache() => sl<OnboardingGuard>().resetCache();

/// Layar untuk [OnboardingStatus.unknown].
const dataPendingRoute = '/data-belum-termuat';

/// Layar selama nasib akun yang diminta dihapus belum pasti.
const deletionPendingRoute = '/hapus-akun-belum-pasti';

/// Alur sama dengan "Keluar" di halaman Saya: antrean yang belum terkirim
/// tidak disapu diam-diam.
Future<void> _keluarDariLayarTunggu(BuildContext context) =>
    mintaKeluar(context, changes: sl<UnsentChanges>());

/// Rute publik (tanpa auth). Top-level (T-3) agar dipakai bersama `_redirect`
/// dan `redirectForAuthedUser`.
const publicRoutes = ['/splash', '/login', '/register'];

Future<String?> _redirect(BuildContext context, GoRouterState state) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    final location = state.uri.path;

    // SplashPage mengontrol timingnya sendiri — jangan interrupt
    if (location == '/splash') return null;

    if (user == null) {
      sl<OnboardingGuard>().resetCache(); // reset saat logout
      sl<BootstrapCoordinator>()
          .reset(); // Temuan 1: bootstrap fresh utk user berikutnya
      sl<StreakBloc>().resetForNewSession(); // D-16: buang state akun lama
      // CRITICAL-1: `ChallengeBloc` juga `registerLazySingleton` seumur
      // proses — tanpa ini, akun berikutnya yang login di minggu yang SAMA
      // mewarisi `lastEnsuredWeekKey`/`snapshot`/`lastOutcome` akun lama.
      sl<ChallengeBloc>().resetForNewSession();
      return publicRoutes.contains(location) ? null : '/login';
    }

    // Temuan 1/T-3: gate + guard (dapat diuji). `await` wajib: tanpa itu galat
    // melewati `catch` di bawah dan go_router menampilkan halaman galat.
    return await redirectForAuthedUser(location);
  } catch (e, stack) {
    _keCrashlytics(tanpaIsi(e), stack); // M2 — tersaring & tak melempar
    return '/login';
  }
}

void _keCrashlytics(Object e, StackTrace s) {
  try {
    FirebaseCrashlytics.instance.recordError(e, s);
  } catch (_) {}
}

/// Cabang redirect user terautentikasi. Diekstrak agar **dapat diuji tanpa**
/// `FirebaseAuth.instance` (T-3). WAJIB `await ensure()` SEBELUM `guard.status()`:
/// memo per-sesi (jalan sekali), `ensure()` me-reset cache guard di akhir →
/// guard membaca state ter-bootstrap (tutup jalur fresh-login/reinstall, Temuan 1).
///
/// V1 — `ensure()` gagal berarti pemilik data tak terikat: arahkan ke `/login`
/// tanpa membaca status apa pun (gagal-tertutup). [recordError] = seam test
/// (pola `SyncService.recordError`, P16); produksi = Crashlytics.
Future<String?> redirectForAuthedUser(
  String location, {
  void Function(Object error, StackTrace stack)? recordError,
}) async {
  // Sebelum ensure(): bootstrap menulis ke akun yang mungkin sudah terhapus.
  if (sl<AccountDeletionResolver>().isWaiting) {
    return location == deletionPendingRoute ? null : deletionPendingRoute;
  }
  try {
    await sl<BootstrapCoordinator>().ensure();
  } catch (e, stack) {
    // §7.2 — galat bind bisa membawa uid di `parameters:`.
    (recordError ?? _keCrashlytics)(tanpaIsi(e), stack);
    return '/login';
  }
  final status = await sl<OnboardingGuard>().status();
  switch (status) {
    case OnboardingStatus.needsProfile:
      return location == '/profile-setup' ? null : '/profile-setup';
    case OnboardingStatus.needsBudget:
      return location == '/onboarding' ? null : '/onboarding';
    case OnboardingStatus.done:
      if (publicRoutes.contains(location) ||
          location == '/onboarding' ||
          location == '/profile-setup' ||
          location == dataPendingRoute ||
          location == deletionPendingRoute) {
        return '/dashboard';
      }
      return null;
    case OnboardingStatus.unknown:
      return location == dataPendingRoute ? null : dataPendingRoute;
  }
}

/// Penjaga `extra` untuk rute ubah tagihan.
///
/// Fungsi murni, bukan closure di dalam `GoRoute`, supaya bisa diuji tanpa
/// membangun `GoRouterState` (konstruktornya tak ditujukan untuk pemakaian
/// langsung). Mengembalikan null = boleh lanjut; string = belokkan ke sana.
///
/// `extra` yang bukan [BillEntity] hanya terjadi pada deep-link atau
/// restorasi proses — tapi tanpa penjaga ini, keduanya berakhir sebagai
/// cast exception di depan mata pengguna.
String? billEditGuard(Object? extra) => extra is BillEntity ? null : '/bills';

/// Callback `redirect` untuk rute ubah tagihan.
///
/// Diangkat jadi fungsi tingkat-atas bernama — bukan closure inline — supaya
/// test bisa mengunci IDENTITASNYA (`same(billEditRedirect)`), bukan sekadar
/// memastikan `redirect` tidak null. Closure inline lolos dari mutasi seperti
/// `redirect: (context, state) => null`: keberadaannya tetap non-null, tapi
/// isinya sudah berhenti memanggil `billEditGuard` sama sekali.
String? billEditRedirect(BuildContext context, GoRouterState state) =>
    billEditGuard(state.extra);

final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// E13 lapis 1 (S-F5) — HANYA format. Id tak sah → Riwayat tanpa pesan.
/// Ketiadaan data ditangani halaman (lapis 2, `NotFound` dari stream).
String? splitIdGuard(String? id) =>
    id != null && _uuidV4.hasMatch(id) ? null : '/split';

/// Fungsi tingkat-atas bernama — identitasnya dikunci test (pola
/// `billEditRedirect`).
String? splitIdRedirect(BuildContext context, GoRouterState state) =>
    splitIdGuard(state.pathParameters['id']);

/// Subtree rute Bagi Tagihan (A3). Diekstrak (pola `buildBillsRoute`) agar
/// bentuknya bisa diuji tanpa `createAppRouter()`. Anak
/// `:id` = detail. BLoC `create:` (BUKAN `.value`) — factory per kunjungan (N1).
GoRoute buildSplitRoute() => GoRoute(
  path: '/split',
  builder: (context, state) => BlocProvider(
    create: (_) => sl<SplitListBloc>()..add(const SplitListStarted()),
    child: const SplitListPage(),
  ),
  // Urutan penting: `new` HARUS sebelum pola `:id`.
  routes: [
    GoRoute(
      path: 'new',
      builder: (context, state) => BlocProvider(
        create: (_) => sl<SplitEditorBloc>()..add(const SplitEditorOpened()),
        child: const SplitEditorPage(),
      ),
    ),
    GoRoute(
      path: ':id/edit',
      redirect: splitIdRedirect,
      builder: (context, state) => BlocProvider(
        create: (_) =>
            sl<SplitEditorBloc>()
              ..add(SplitEditorOpened(splitId: state.pathParameters['id'])),
        child: const SplitEditorPage(),
      ),
    ),
    GoRoute(
      path: ':id',
      redirect: splitIdRedirect,
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return BlocProvider(
          create: (_) => sl<SplitDetailBloc>()..add(SplitDetailStarted(id)),
          child: SplitDetailPage(splitId: id),
        );
      },
    ),
  ],
);

/// Subtree rute Tagihan.
///
/// DIEKSTRAK dari daftar `routes:` supaya bentuknya bisa diuji tanpa
/// `createAppRouter()` — router penuh menyeret `FirebaseAuth.instance` dan
/// seluruh `injection_container` ke dalam widget test.
GoRoute buildBillsRoute() => GoRoute(
  path: '/bills',
  pageBuilder: (context, state) => NoTransitionPage(
    key: state.pageKey,
    // BlocProvider.value karena BillsBloc adalah singleton — jangan
    // di-close saat route di-pop (mirror pola /goals).
    //
    // CategoryBloc ikut dipasang DI SINI, bukan hanya di rute form:
    // baris daftar menggambar ikon kategori (spec §4.3), dan pemetaan
    // slug → iconSlug hanya bisa dibaca dari bloc ini. Rute anak di
    // go_router TIDAK mewarisi provider induk — itu milik ShellRoute —
    // jadi tiap rute memasang providernya sendiri.
    child: MultiBlocProvider(
      providers: [
        BlocProvider.value(value: sl<BillsBloc>()),
        BlocProvider(
          create: (_) => sl<CategoryBloc>()..add(const LoadCategories()),
        ),
      ],
      child: const BillsListPage(),
    ),
  ),
  routes: [
    GoRoute(
      path: 'new',
      builder: (context, state) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: sl<BillsBloc>()),
          BlocProvider(
            create: (_) => sl<CategoryBloc>()..add(const LoadCategories()),
          ),
        ],
        child: const BillFormPage(),
      ),
    ),
    GoRoute(
      path: ':id/edit',
      // Penjaga `extra` DI SINI, bukan di dalam `builder`. Menavigasi dari
      // dalam builder adalah navigasi-saat-build: ia menjadwalkan
      // perubahan rute selagi pohon rute sedang dibangun. `redirect`
      // berjalan sebelum ada yang dibangun, jadi tak ada yang perlu
      // dibatalkan. Kasus ini hanya terjadi pada deep-link/restore, tapi
      // tanpa penjaga ia adalah cast exception.
      //
      // Logikanya tinggal di `billEditGuard` — fungsi murni tingkat-atas —
      // supaya bisa diuji tanpa membangun GoRouterState [Audit B4]. Callback
      // ini sendiri diangkat jadi `billEditRedirect` (bukan closure inline)
      // supaya test bisa mengunci identitasnya, bukan cuma keberadaannya.
      redirect: billEditRedirect,
      builder: (context, state) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: sl<BillsBloc>()),
          BlocProvider(
            create: (_) => sl<CategoryBloc>()..add(const LoadCategories()),
          ),
        ],
        child: BillFormPage(bill: state.extra as BillEntity),
      ),
    ),
  ],
);
