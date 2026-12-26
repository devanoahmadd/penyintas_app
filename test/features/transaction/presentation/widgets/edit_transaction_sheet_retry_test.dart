import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/update_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/edit_transaction_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/widgets/edit_transaction_sheet.dart';

import '../../../split/presentation/split_test_app.dart';

class _Update extends Mock implements UpdateTransactionUseCase {}

class _FakeTx extends Fake implements UpdateTransactionParams {}

final _tx = TransactionEntity(
  id: 'split_s1',
  amount: 30000,
  category: 'food',
  type: TransactionType.expense,
  note: 'Warung',
  date: DateTime(2026, 9, 24, 12),
  isFixed: false,
  isSynced: false,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
  sourceSplitId: 's1',
);

/// I3 — sheet edit pulih sesudah simpan gagal.
void main() {
  late AppLocalizations l10n;
  late _Update update;

  setUpAll(() async {
    await initializeDateFormatting();
    registerFallbackValue(_FakeTx());
    l10n = await muatL10n();
  });
  setUp(() => update = _Update());

  Future<void> buka(WidgetTester tester) async {
    layarSempit(tester, lebar: 400, tinggi: 1000);
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                builder: (_) => BlocProvider(
                  create: (_) => EditTransactionBloc(
                    updateTransaction: update,
                    initial: _tx,
                  ),
                  // Terkunci: numpad tak terbuka otomatis.
                  child: const EditTransactionSheet(splitLockTitle: 'Warung'),
                ),
              ),
              child: const Text('BUKA'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('BUKA'));
    await tester.pumpAndSettle();
  }

  final tombolSimpan = find.byType(ElevatedButton);

  Future<void> isiCatatanLaluSimpan(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'Catatan baru');
    await tester.tap(tombolSimpan);
    await tester.pumpAndSettle();
  }

  void expectSheetPulih(WidgetTester tester) {
    expect(find.text('30.000'), findsOneWidget);
    expect(find.text('Catatan baru'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(tombolSimpan).onPressed, isNotNull);
  }

  testWidgets(
    'I3 · gagal sekali → SnackBar, nominal & isian utuh, tombol aktif, simpan kedua berhasil',
    (tester) async {
      var ke = 0;
      when(() => update(any())).thenAnswer(
        (_) async => ke++ == 0
            ? const Left(CacheFailure('Gagal menyimpan'))
            : const Right(null),
      );
      await buka(tester);
      await isiCatatanLaluSimpan(tester);
      expect(find.text('Gagal menyimpan'), findsOneWidget);
      expectSheetPulih(tester);

      await tester.tap(tombolSimpan);
      await tester.pumpAndSettle();
      expect(find.byType(EditTransactionSheet), findsNothing);
      final kirim = verify(() => update(captureAny())).captured;
      expect(kirim, hasLength(2));
      expect(
        (kirim.last as UpdateTransactionParams).transaction.note,
        'Catatan baru',
      );
      expect((kirim.last as UpdateTransactionParams).transaction.amount, 30000);
    },
  );

  testWidgets('I3 · sesi berganti → tanpa SnackBar, sheet pulih', (
    tester,
  ) async {
    when(
      () => update(any()),
    ).thenAnswer((_) async => const Left(SessionChangedFailure()));
    await buka(tester);
    await isiCatatanLaluSimpan(tester);
    expect(find.byType(SnackBar), findsNothing);
    expectSheetPulih(tester);
  });
}
