import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

abstract class TransactionRepository {
  Future<Either<Failure, void>> addTransaction(TransactionEntity transaction);

  /// [goalChanged] `false` = tautan goal yang tersimpan tidak disentuh, kecuali
  /// jenisnya pengeluaran (selalu dilepas).
  Future<Either<Failure, void>> updateTransaction(
    TransactionEntity transaction, {
    bool goalChanged = false,
  });
  Future<Either<Failure, void>> deleteTransaction(String id);
  Future<Either<Failure, List<TransactionEntity>>> getTransactions({
    required DateTime from,
    required DateTime to,
    String? categoryFilter,
  });
  Stream<Either<Failure, List<TransactionEntity>>> watchTodayTransactions();

  /// Sinyal perubahan transaksi (tambah/edit/hapus) dari entry-point mana pun.
  /// Konsumen reaktif (mis. BudgetLimitsBloc) memakai ini untuk memicu
  /// recompute agar angka turunan (spent per kategori) tidak basi.
  Stream<void> watchTransactionChanges();

  /// Hapus semua transaksi bersumber tagihan [billId].
  ///
  /// NOL PEMANGGIL secara sengaja — lihat keputusan D7 di
  /// [DeleteTransactionsBySourceBillUseCase]. Jangan sambungkan ke
  /// `BillsBloc._onDeleted`.
  Future<Either<Failure, void>> deleteTransactionsBySourceBill(int billId);
}
