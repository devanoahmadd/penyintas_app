import 'package:dartz/dartz.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

abstract class SplitRepository {
  /// Riwayat — kolom saja, tanpa decode payload (R1).
  Stream<Either<Failure, List<SplitHeader>>> watchSplits();

  /// Ringkasan per bulan kalender untuk header Riwayat.
  Stream<Either<Failure, List<SplitMonthlySummary>>> watchMonthlySummaries();

  /// Detail/edit — `SplitLoaded` | `SplitUnopenable` | `SplitMissing`.
  Stream<Either<Failure, SplitLoad>> watchSplit(String id);

  /// Detail (N3) — transaksi `split_{id}`; null bila belum dicatat.
  Stream<Either<Failure, TransactionEntity?>> watchLinkedTransaction(
    String splitId,
  );

  /// E8 tahap 1 — nol tulisan.
  Future<Either<Failure, SplitSaveOutcome>> previewSave(
    SplitSaveRequest request,
  );

  /// E8 tahap 2 — satu unit kerja atomik (§6.4).
  Future<Either<Failure, SplitSaveOutcome>> commitSave(
    SplitSaveRequest request,
  );
  Future<Either<Failure, RecordShareOutcome>> recordMyShare({
    required String splitId,
    required String category,
  });
  Future<Either<Failure, DeletedSplitSnapshot>> deleteSplit({
    required String splitId,
    required bool alsoDeleteTx,
  });
  Future<Either<Failure, Unit>> undoDeleteSplit(DeletedSplitSnapshot snapshot);

  /// S-C7 — mode & kategori turunan dari data.
  Future<Either<Failure, SplitDefaults>> getDefaults();

  /// S-C6 — dari 50 split terbaru, maks 12.
  Future<Either<Failure, List<String>>> getNameSuggestions({
    required Set<String> excludeNameKeys,
  });

  /// §6.2 — evaluasi ulang baris `payloadState ≠ ok` (saat app start).
  Future<Either<Failure, int>> reevaluatePayloadStates();

  /// §6.5 — restore insert-if-absent berhalaman. Tanpa flush di depan (K5a),
  /// tanpa flag "sudah restore" (idempoten). Jumlah baris tersisip.
  Future<Either<Failure, int>> syncSplitsFromRemote();

  /// #315 — `true` bila riwayat cloud sudah tertarik tuntas di sesi ini;
  /// bila belum, mencoba menarik SEKALI (tanpa retry otomatis).
  Future<Either<Failure, bool>> ensureSplitsRestored();
}
