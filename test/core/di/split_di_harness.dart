import 'package:cloud_firestore/cloud_firestore.dart' hide Transaction;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/di/split_injection.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/sync/sync_service.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_categories_usecase.dart';

class _Net extends Mock implements NetworkInfo {}

class _Prefs extends Mock implements PreferencesRepository {}

class _KategoriPalsu extends Mock implements GetCategoriesUseCase {}

/// Palsu `AnalyticsService` — telemetri split tak boleh memanggil Firebase nyata.
class SplitMockAnalytics extends Mock implements AnalyticsService {}

/// Palsu `FirebaseAuth` — publik karena test Task 13 menyetel `currentUser`.
class SplitMockAuth extends Mock implements FirebaseAuth {}

/// Palsu `SyncService` — publik karena test Task 13 memverifikasi `requestFlush`.
class SplitMockSync extends Mock implements SyncService {}

/// Palsu `User` Firebase.
class SplitMockUser extends Mock implements User {}

/// Menyiapkan `GetIt` terisolasi dengan dependensi luar palsu — `init()`
/// sungguhan butuh Firebase penuh (preseden `challenge_bloc_test.dart`).
/// Dipakai bersama test DI split (Task 13, 17, 18, 22).
GetIt siapkanGetIt(AppDatabase db, {FirebaseAuth? auth, SyncService? sync}) {
  final g = GetIt.asNewInstance();
  g.registerSingleton<AppDatabase>(db);
  g.registerSingleton<FirebaseFirestore>(FakeFirebaseFirestore());
  g.registerSingleton<NetworkInfo>(_Net());
  g.registerSingleton<AppClock>(const SystemClock());
  g.registerSingleton<SessionGuard>(
    SessionGuard(db: db, auth: auth ?? SplitMockAuth()),
  );
  g.registerSingleton<PreferencesRepository>(_Prefs());
  g.registerSingleton<SyncService>(sync ?? SplitMockSync());
  g.registerSingleton<GetCategoriesUseCase>(_KategoriPalsu());
  g.registerSingleton<AnalyticsService>(SplitMockAnalytics());
  registerSplit(g);
  return g;
}
