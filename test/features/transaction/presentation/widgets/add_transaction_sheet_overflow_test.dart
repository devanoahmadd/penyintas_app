import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/add_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_categories_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/add_transaction_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/widgets/add_transaction_sheet.dart';

import '../../../split/presentation/split_test_app.dart';

class _Add extends Mock implements AddTransactionUseCase {}

class _GetCategories extends Mock implements GetCategoriesUseCase {}

void main() {
  late AppLocalizations l10n;

  setUpAll(() async {
    await initializeDateFormatting();
    registerFallbackValue(NoParams());
    l10n = await muatL10n();
  });

  const layar = <(double, double)>[(320, 568), (800, 600)];
  for (final (w, h) in layar) {
    for (final skala in [1.0, 2.0]) {
      testWidgets('numpad tambah $w x $h skala $skala: tanpa overflow', (
        tester,
      ) async {
        layarSempit(tester, lebar: w, tinggi: h);
        // Kumpulkan SEMUA galat layout (takeException hanya mengembalikan satu).
        final galat = <String>[];
        final asli = FlutterError.onError;
        FlutterError.onError = (d) => galat.add(d.exceptionAsString());
        addTearDown(() => FlutterError.onError = asli);
        tester.platformDispatcher.textScaleFactorTestValue = skala;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final getCategories = _GetCategories();
        when(
          () => getCategories(any()),
        ).thenAnswer((_) async => const Right(<CategoryEntity>[]));
        final bloc = AddTransactionBloc(
          addTransaction: _Add(),
          getCategories: getCategories,
        );
        addTearDown(bloc.close);
        await tester.pumpWidget(
          splitTestApp(
            l10n: l10n,
            home: Scaffold(
              body: BlocProvider<AddTransactionBloc>.value(
                value: bloc,
                child: const AddTransactionSheet(),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(l10n.txDoneBtn), findsOneWidget);
        // Hanya luberan VERTIKAL (numpad) yang dinilai; luberan horizontal
        // sheet utama (header/tanggal, di luar lingkup) dilaporkan terpisah.
        expect(
          galat.where((e) => e.contains('on the bottom')),
          isEmpty,
          reason: 'numpad tambah overflow vertikal',
        );
      });
    }
  }

  // Header & baris tanggal di layar sempit: SEMUA luberan (termasuk
  // horizontal) dinilai.
  for (final lang in ['id', 'en']) {
    for (final skala in [1.0, 2.0]) {
      testWidgets('sheet tambah 320 dp $lang skala $skala: tanpa overflow', (
        tester,
      ) async {
        final teks = await tester.runAsync(() => muatL10n(lang));
        layarSempit(tester, tinggi: 568);
        tester.platformDispatcher.textScaleFactorTestValue = skala;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final galat = <String>[];
        final asli = FlutterError.onError;
        FlutterError.onError = (d) => galat.add(d.exceptionAsString());
        final getCategories = _GetCategories();
        when(
          () => getCategories(any()),
        ).thenAnswer((_) async => const Right(<CategoryEntity>[]));
        final bloc = AddTransactionBloc(
          addTransaction: _Add(),
          getCategories: getCategories,
        );
        addTearDown(bloc.close);
        await tester.pumpWidget(
          splitTestApp(
            l10n: teks!,
            home: Scaffold(
              body: BlocProvider<AddTransactionBloc>.value(
                value: bloc,
                child: const AddTransactionSheet(),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        FlutterError.onError = asli; // sebelum expect: galat test tetap tampil
        expect(galat, isEmpty);
        // Tombol tutup tetap di dalam layar, tak terdorong judul.
        final tutup = tester.getRect(
          find.byIcon(Icons.close, skipOffstage: false),
        );
        expect(tutup.right, lessThanOrEqualTo(320));
        expect(find.text(teks.txRecordTitle), findsOneWidget);
      });
    }
  }
}
