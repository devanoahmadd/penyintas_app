import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

abstract class BillRepository {
  /// Stream bill aktif, terurut jatuh tempo terdekat dulu.
  Stream<Either<Failure, List<BillEntity>>> watchActiveBills();

  /// Simpan bill baru. Return id lokal autoincrement (dipakai jadwal notif).
  Future<Either<Failure, int>> createBill(BillModel model);

  /// [seen] = keadaan tagihan saat form dibuka. Sudah berbeda atau tagihannya
  /// terhapus → `BillChangedFailure`, tanpa menulis apa pun. Progres dan status
  /// di [model] diabaikan; keduanya milik pembayaran.
  Future<Either<Failure, void>> updateBill({
    required int id,
    required BillProgress seen,
    required BillModel model,
  });

  Future<Either<Failure, void>> deleteBill(int id);

  /// Ambil satu bill sebagai entity by id lokal (null bila tak dikenal).
  /// Dipakai "tandai lunas" untuk kategori dan bentuk tagihannya.
  Future<Either<Failure, BillEntity?>> getBillById(int id);

  /// Majukan tagihan dan catat [transaction] dalam satu operasi. Mengembalikan
  /// keadaan SESUDAH bayar, dibaca ulang dari baris. Tagihan sudah tidak seperti
  /// [seen] (mis. dibayar dua kali) → `BillChangedFailure`, tanpa menulis.
  Future<Either<Failure, BillProgress>> payBill({
    required int billId,
    required BillProgress seen,
    TransactionEntity? transaction,
  });

  /// Pulihkan tagihan ke [restoreTo] dan hapus transaksi [txId]. Ditolak dengan
  /// `BillChangedFailure` bila tagihan sudah tidak seperti [expected].
  Future<Either<Failure, void>> undoBillPayment({
    required int billId,
    required BillProgress expected,
    required BillProgress restoreTo,
    String? txId,
  });

  /// Hydrate bill dari Firestore SEKALI saat tabel lokal kosong
  /// (reinstall / ganti device / login akun lama) — pull-all-on-first-sync.
  /// Return jumlah bill yang dipulihkan (0 bila lokal berisi/offline/remote
  /// kosong).
  Future<Either<Failure, int>> syncBillsFromRemote();
}
