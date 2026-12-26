import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/di/injection_container.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/app_lock/domain/entities/app_lock_config.dart';
import 'package:penyintas_app/features/app_lock/domain/repositories/app_lock_repository.dart';
import 'package:penyintas_app/features/challenge/presentation/bloc/challenge_bloc.dart';
import 'package:penyintas_app/features/challenge/presentation/bloc/challenge_event.dart';
import 'package:penyintas_app/features/challenge/presentation/bloc/challenge_state.dart';
import 'package:penyintas_app/features/notification/domain/repositories/notification_repository.dart';
import 'package:penyintas_app/features/notification/presentation/bloc/notification_bloc.dart';
import 'package:penyintas_app/features/notification/presentation/bloc/notification_event.dart';
import 'package:penyintas_app/features/notification/presentation/bloc/notification_state.dart';
import 'package:penyintas_app/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:penyintas_app/features/settings/presentation/pages/settings_page.dart';

import '../../../helpers/penulis.dart';

class _Repo extends Mock implements NotificationRepository {}

class _AppLock extends Mock implements AppLockRepository {}

class _Notif extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

class _Settings extends MockBloc<SettingsEvent, SettingsState>
    implements SettingsBloc {}

class _Challenge extends MockBloc<ChallengeEvent, ChallengeState>
    implements ChallengeBloc {}

class _L10n extends LocalizationsDelegate<AppLocalizations> {
  const _L10n(this._nilai);
  final AppLocalizations _nilai;
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<AppLocalizations> load(Locale locale) async => _nilai;
  @override
  bool shouldReload(_) => false;
}

void main() {
  late AppLocalizations l10n;
  late AppDatabase db;
  late _Repo repo;
  late _Notif notif;
  late StreamController<NotificationState> keadaan;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    l10n = await AppLocalizations.delegate.load(const Locale('id'));
    PackageInfo.setMockInitialValues(
      appName: 'penyintas',
      packageName: 'x',
      version: '1',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.select(db.appSettings).get(); // buka sebelum waktu palsu
    repo = _Repo();
    notif = _Notif();
    keadaan = StreamController<NotificationState>.broadcast();
    whenListen(
      notif,
      keadaan.stream,
      initialState: const NotificationInitial(),
    );
    final kunci = _AppLock();
    when(() => kunci.readConfig()).thenAnswer(
      (_) async => const AppLockConfig(
        enabled: false,
        hasPin: false,
        biometricEnabled: false,
      ),
    );
    when(() => kunci.isBiometricAvailable()).thenAnswer((_) async => false);
    final tantangan = _Challenge();
    whenListen(
      tantangan,
      const Stream<ChallengeState>.empty(),
      initialState: const ChallengeState(status: ChallengeViewStatus.loading),
    );
    sl
      ..registerSingleton<AppDatabase>(db)
      ..registerSingleton<FirebaseAuth>(authDengan('u1'))
      ..registerSingleton<NotificationRepository>(repo)
      ..registerSingleton<AppLockRepository>(kunci)
      ..registerSingleton<ChallengeBloc>(tantangan);
  });
  tearDown(() async {
    await sl.reset();
    await keadaan.close();
    await db.close();
  });

  Future<void> buka(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1080, 6000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = _Settings();
    whenListen(
      settings,
      const Stream<SettingsState>.empty(),
      initialState: const SettingsState.initial(),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: [
          _L10n(l10n),
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        home: MultiBlocProvider(
          providers: [
            BlocProvider<NotificationBloc>.value(value: notif),
            BlocProvider<SettingsBloc>.value(value: settings),
          ],
          child: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder sakelar() =>
      find.widgetWithText(SwitchListTile, l10n.settingsPushTitle);
  bool nyala(WidgetTester tester) =>
      tester.widget<SwitchListTile>(sakelar()).value;

  testWidgets('sakelar digeser selagi nilai awal dimuat → tetap di posisi '
      'pengguna', (tester) async {
    final jawaban = Completer<Either<Failure, bool>>();
    when(() => repo.getPushEnabled('u1')).thenAnswer((_) => jawaban.future);
    await buka(tester);

    await tester.tap(sakelar());
    await tester.pump();
    expect(nyala(tester), isFalse);

    jawaban.complete(const Right(true));
    await tester.pumpAndSettle();
    expect(nyala(tester), isFalse);
  });

  testWidgets('gagal simpan → sakelar kembali ke nilai tersimpan', (
    tester,
  ) async {
    // Nilai awal macet: "sebelumnya" di layar (nyala) bukan yang tersimpan.
    final awal = Completer<Either<Failure, bool>>();
    final jawaban = [
      awal.future,
      Future.value(const Right<Failure, bool>(false)),
    ];
    when(
      () => repo.getPushEnabled('u1'),
    ).thenAnswer((_) => jawaban.removeAt(0));
    await buka(tester);
    await tester.tap(sakelar());
    await tester.pump();
    await tester.tap(sakelar());
    await tester.pump();
    expect(nyala(tester), isTrue);

    keadaan.add(const NotificationError('x'));
    await tester.pumpAndSettle();
    expect(nyala(tester), isFalse);
    expect(find.text(l10n.settingsErrorPush('x')), findsOneWidget);
    verify(() => repo.getPushEnabled('u1')).called(2);
  });
}
