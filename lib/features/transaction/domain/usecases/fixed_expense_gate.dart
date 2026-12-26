import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

/// Gerbang M1, satu-satunya tempat: `isFixed` hanya sah bila ada potongan di
/// muka (`fixedExpenses > 0`).
///
/// Hanya bisa MEMATIKAN: kalau bisa menyalakan, opt-out pengguna di sheet bayar
/// tagihan akan ditimpa. `UpdateTransactionUseCase` sengaja tidak memakainya,
/// karena itu membalik angka bulan lalu saat `fixedExpenses` berubah.
class FixedExpenseGate {
  const FixedExpenseGate(this._budget);
  final BudgetRepository _budget;

  Future<TransactionEntity> apply(TransactionEntity t) async {
    // Anggaran tidak ditanya kalau jawabannya tak bisa mengubah apa pun: ini
    // jalur terpanas (catat pengeluaran harian).
    if (!t.isFixed) return t;
    // `Left` = pengaturan belum diisi = `fixedExpenses` 0.
    final fixedExpenses = (await _budget.getBudgetSettings()).fold(
      (_) => 0,
      (s) => s.fixedExpenses,
    );
    return fixedExpenses > 0 ? t : t.copyWith(isFixed: false);
  }
}
