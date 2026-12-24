import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/routing/onboarding_gate.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_settings_entity.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/onboarding/data/datasources/onboarding_local_datasource.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';

class _MockBudget extends Mock implements BudgetRepository {}

class _MockOnb extends Mock implements OnboardingLocalDataSource {}

class _MockPrefs extends Mock implements PreferencesRepository {}

class _MockSession extends Mock implements SessionGuard {}

typedef _JawabanBudget = Either<Failure, BudgetSettingsEntity?>;
typedef _JawabanProfil = Either<Failure, Unit>;

void main() {
  late _MockBudget budget;
  late _MockOnb onb;
  late _MockPrefs prefs;
  late _MockSession session;
  late SessionToken? token;
  late int kabar;

  const gagal = ServerFailure('unavailable');
  const batas = Duration(milliseconds: 60);

  setUpAll(() => registerFallbackValue(const SessionToken('u', 0)));

  setUp(() {
    budget = _MockBudget();
    onb = _MockOnb();
    prefs = _MockPrefs();
    session = _MockSession();
    token = const SessionToken('u1', 0);
    kabar = 0;
    when(() => session.capture()).thenAnswer((_) => token);
    when(
      () => session.isCurrent(any()),
    ).thenAnswer((i) => i.positionalArguments.first == token);
    when(() => onb.isOnboardingCompleted()).thenAnswer((_) async => false);
  });

  /// Tiap panggilan mengambil jawaban berikutnya; yang terakhir diulang.
  void jawabBudget(List<Future<_JawabanBudget> Function()> isi) {
    var i = 0;
    when(
      () => budget.syncBudgetFromRemote(),
    ).thenAnswer((_) => isi[i < isi.length - 1 ? i++ : i]());
  }

  void jawabProfil(List<Future<_JawabanProfil> Function()> isi) {
    var i = 0;
    when(
      () => prefs.syncOnLaunch(
        budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
      ),
    ).thenAnswer((_) => isi[i < isi.length - 1 ? i++ : i]());
  }

  int panggilanBudget() =>
      verify(() => budget.syncBudgetFromRemote()).callCount;

  void profilTakDitarik() => verifyNever(
    () => prefs.syncOnLaunch(
      budgetOnboardingCompleted: any(named: 'budgetOnboardingCompleted'),
    ),
  );

  Future<_JawabanBudget> budgetAda() async => const Right(null);
  Future<_JawabanBudget> budgetGagal() async => const Left(gagal);
  Future<_JawabanProfil> profilAda() async => const Right(unit);
  Future<_JawabanProfil> profilGagal() async => const Left(gagal);

  OnboardingGate buat() => OnboardingGate(
    budgetRepository: budget,
    onboardingDs: onb,
    prefsRepo: prefs,
    session: session,
    pullTimeout: batas,
  )..addListener(() => kabar++);

  test('budget lalu profil dijawab server → keduanya true', () async {
    jawabBudget([budgetAda]);
    jawabProfil([profilAda]);
    final g = buat();
    expect((g.budgetAnswered, g.profileAnswered), (false, false));
    await g.pull();
    expect((g.budgetAnswered, g.profileAnswered), (true, true));
    expect(kabar, 2, reason: 'sekali per jawaban yang menjadi true');
  });

  test(
    'budget Left → profil tidak ditarik, keduanya false, kabar sekali',
    () async {
      jawabBudget([budgetGagal]);
      jawabProfil([profilAda]);
      final g = buat();
      await g.pull();
      expect((g.budgetAnswered, g.profileAnswered), (false, false));
      profilTakDitarik();
      expect(kabar, 1);
    },
  );

  test('budget Left+cloud profil kosong, lalu budget Right+profil Left → '
      'profileAnswered tetap false', () async {
    jawabBudget([budgetGagal, budgetAda]);
    jawabProfil([profilGagal]);
    final g = buat();
    await g.pull();
    await g.pull();
    expect((g.budgetAnswered, g.profileAnswered), (true, false));
  });

  test('profil ditarik sesudah budget, dengan nilai isOnboardingCompleted '
      'terbaru', () async {
    var selesai = false;
    when(() => onb.isOnboardingCompleted()).thenAnswer((_) async => selesai);
    jawabBudget([
      () async {
        selesai = true; // restore budget menandai onboarding selesai
        return const Right(null);
      },
    ]);
    jawabProfil([profilAda]);
    await buat().pull();
    verify(() => prefs.syncOnLaunch(budgetOnboardingCompleted: true)).called(1);
  });

  test('jawaban yang sudah didapat tidak turun saat pull berikutnya '
      'gagal', () async {
    jawabBudget([budgetAda, budgetGagal]);
    jawabProfil([profilAda, profilGagal]);
    final g = buat();
    await g.pull();
    await g.pull();
    expect((g.budgetAnswered, g.profileAnswered), (true, true));
  });

  test('budget macet → pull() selesai dalam pullTimeout; jawaban yang tiba '
      'kemudian tetap dipakai', () async {
    final macet = Completer<_JawabanBudget>();
    jawabBudget([() => macet.future]);
    jawabProfil([profilAda]);
    final g = buat();
    await g.pull().timeout(const Duration(seconds: 2));
    expect((g.budgetAnswered, g.profileAnswered), (false, false));
    expect(kabar, 0);

    macet.complete(const Right(null));
    await pumpEventQueue();
    expect((g.budgetAnswered, g.profileAnswered), (true, true));
    expect(kabar, 2);
  });

  test('pull() kedua di bawah pullTimeout → remote dipanggil sekali', () async {
    final macet = Completer<_JawabanBudget>();
    jawabBudget([() => macet.future]);
    jawabProfil([profilAda]);
    final g = buat();
    final a = g.pull();
    final b = g.pull();
    macet.complete(const Right(null));
    await Future.wait([a, b]);
    expect(panggilanBudget(), 1);
    expect(g.profileAnswered, isTrue);
  });

  test('pull() kedua sesudah pullTimeout → rangkaian baru; Left lama '
      'diabaikan', () async {
    final lama = Completer<_JawabanBudget>();
    final baru = Completer<_JawabanBudget>();
    jawabBudget([() => lama.future, () => baru.future]);
    jawabProfil([profilAda]);
    final g = buat();
    await g.pull();
    final kedua = g.pull();
    expect(panggilanBudget(), 2);

    lama.complete(const Left(gagal));
    await pumpEventQueue();
    expect(kabar, 0, reason: 'Left dari rangkaian lama bukan kabar');

    baru.complete(const Right(null));
    await kedua;
    expect((g.budgetAnswered, g.profileAnswered), (true, true));
  });

  test('Right dari rangkaian lama tetap diterima', () async {
    final lama = Completer<_JawabanBudget>();
    jawabBudget([() => lama.future, () => Completer<_JawabanBudget>().future]);
    jawabProfil([profilAda]);
    final g = buat();
    await g.pull();
    unawaited(g.pull());
    lama.complete(const Right(null));
    await pumpEventQueue();
    expect((g.budgetAnswered, g.profileAnswered), (true, true));
  });

  test('reset() saat pull berjalan → hasil lama tidak mengubah status dan '
      'tidak memberi tahu', () async {
    final macet = Completer<_JawabanBudget>();
    jawabBudget([() => macet.future]);
    jawabProfil([profilAda]);
    final g = buat();
    final p = g.pull();
    g.reset();
    macet.complete(const Right(null));
    await p;
    await pumpEventQueue();
    expect((g.budgetAnswered, g.profileAnswered, kabar), (false, false, 0));
    profilTakDitarik();
  });

  test('reset() mengembalikan jawaban ke false', () async {
    jawabBudget([budgetAda]);
    jawabProfil([profilAda]);
    final g = buat();
    await g.pull();
    g.reset();
    expect((g.budgetAnswered, g.profileAnswered), (false, false));
  });

  test('rangkaian gagal seketika → pull() berikutnya memanggil remote '
      'lagi', () async {
    jawabBudget([budgetGagal, budgetAda]);
    jawabProfil([profilAda]);
    final g = buat();
    await g.pull();
    await g.pull();
    expect(panggilanBudget(), 2);
    expect(g.profileAnswered, isTrue);
  });

  test('sapuan selagi profil ditarik (sebelum reset) → profileAnswered '
      'tetap false, tak ada kabar susulan', () async {
    final profil = Completer<_JawabanProfil>();
    jawabBudget([budgetAda]);
    jawabProfil([() => profil.future]);
    final g = buat();
    final p = g.pull();
    await pumpEventQueue();
    expect(kabar, 1); // budget
    token = const SessionToken('u1', 1); // epoch naik di awal sapuan
    profil.complete(const Right(unit));
    await p;
    expect(g.profileAnswered, isFalse);
    expect(kabar, 1);
  });

  test('sesi tersegel → tidak menarik apa pun', () async {
    token = null;
    jawabBudget([budgetAda]);
    await buat().pull();
    verifyNever(() => budget.syncBudgetFromRemote());
  });

  test('sesi berganti tanpa reset → pull() tidak menumpang rangkaian akun '
      'lama', () async {
    jawabBudget([() => Completer<_JawabanBudget>().future, budgetAda]);
    jawabProfil([profilAda]);
    final g = buat();
    unawaited(g.pull());
    token = const SessionToken('u2', 1);
    await g.pull();
    expect(panggilanBudget(), 2);
    expect(g.profileAnswered, isTrue);
  });

  test('repository melempar → pull() tetap tidak melempar', () async {
    jawabBudget([() async => throw StateError('x')]);
    final g = buat();
    await g.pull();
    expect(g.budgetAnswered, isFalse);
    expect(kabar, 1);
  });

  test('isLocalComplete: butuh profil DAN budget; galat → false', () async {
    final g = buat();
    var profil = true;
    when(() => prefs.read()).thenAnswer(
      (_) async =>
          PreferencesEntity.defaults.copyWith(profileCompleted: profil),
    );
    expect(await g.isLocalComplete(), isFalse);
    when(() => onb.isOnboardingCompleted()).thenAnswer((_) async => true);
    expect(await g.isLocalComplete(), isTrue);
    profil = false;
    expect(await g.isLocalComplete(), isFalse);
    when(() => prefs.read()).thenThrow(StateError('db'));
    expect(await g.isLocalComplete(), isFalse);
  });
}
