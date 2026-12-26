import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_settings_entity.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/fixed_expense_gate.dart';

class _Budget extends Mock implements BudgetRepository {}

void main() {
  late _Budget budget;
  setUp(() => budget = _Budget());

  final txn = TransactionEntity(
    id: 't1',
    amount: 750000,
    category: 'housing',
    type: TransactionType.expense,
    date: DateTime(2026, 8, 5),
    isFixed: true,
    isSynced: false,
    createdAt: DateTime(2026, 8, 5),
    updatedAt: DateTime(2026, 8, 5),
  );

  for (final (isFixed, tetap, hasil) in [
    (true, 0, false),
    (true, 500000, true),
    (false, 500000, false),
  ]) {
    test('isFixed $isFixed, fixedExpenses $tetap → $hasil', () async {
      when(() => budget.getBudgetSettings()).thenAnswer(
        (_) async => Right(
          BudgetSettingsEntity(
            monthlyIncome: 3000000,
            paymentDate: 25,
            emergencyFundPct: 0.10,
            rentExpense: tetap,
            createdAt: DateTime(2026),
          ),
        ),
      );
      final t = await FixedExpenseGate(
        budget,
      ).apply(txn.copyWith(isFixed: isFixed));
      expect(t.isFixed, hasil);
    });
  }

  test('budget gagal dibaca → false', () async {
    when(
      () => budget.getBudgetSettings(),
    ).thenAnswer((_) async => const Left(CacheFailure('belum diisi')));
    expect((await FixedExpenseGate(budget).apply(txn)).isFixed, isFalse);
  });
}
