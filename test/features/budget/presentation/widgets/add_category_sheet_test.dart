import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/budget/presentation/widgets/add_category_sheet.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/category_bloc.dart';

class _Bloc extends MockBloc<CategoryEvent, CategoryState>
    implements CategoryBloc {}

/// `rootBundle` hanya memuat sekali per berkas di zona uji widget, jadi
/// teksnya dimuat lebih dulu di setUpAll.
class _SyncL10nDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _SyncL10nDelegate(this._l10n);
  final AppLocalizations _l10n;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppLocalizations> load(Locale locale) async => _l10n;

  @override
  bool shouldReload(covariant _SyncL10nDelegate old) => true;
}

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    l10n = await AppLocalizations.delegate.load(const Locale('id'));
  });

  late _Bloc bloc;
  late StreamController<CategoryState> states;

  setUp(() {
    bloc = _Bloc();
    states = StreamController<CategoryState>.broadcast();
    whenListen(
      bloc,
      states.stream,
      initialState: const CategoryLoaded(categories: []),
    );
  });
  tearDown(() => states.close());

  Future<void> bukaSheet(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: [
          _SyncL10nDelegate(l10n),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('id'), Locale('en')],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => BlocProvider<CategoryBloc>.value(
                  value: bloc,
                  child: const AddCategorySheet(),
                ),
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
  }

  Future<void> tekanSimpan(WidgetTester t) async {
    await t.tap(find.byType(FilledButton));
    await t.pump();
  }

  testWidgets('nama 60 karakter terpotong menjadi 40', (t) async {
    await bukaSheet(t);
    await t.enterText(find.byType(TextField), 'a' * 60);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      'a' * 40,
    );
  });

  for (final (nama, state, tertutup, aktif) in [
    (
      'berhasil',
      const CategoryLoaded(
        categories: [],
        successType: CategorySuccessType.created,
      ),
      true,
      false,
    ),
    (
      'batal',
      const CategoryLoaded(categories: [], actionCancelled: true),
      false,
      true,
    ),
    ('muat ulang biasa', const CategoryLoaded(categories: []), false, false),
  ]) {
    testWidgets('sedang menyimpan, $nama', (t) async {
      await bukaSheet(t);
      await t.enterText(find.byType(TextField), 'Kursus');
      await tekanSimpan(t);
      states.add(state);
      // Bukan pumpAndSettle: ada indikator berputar.
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(
        find.byType(AddCategorySheet),
        tertutup ? findsNothing : findsOneWidget,
      );
      if (!tertutup) {
        expect(
          t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null,
          aktif,
        );
      }
      expect(find.byType(SnackBar), findsNothing);
    });
  }
}
