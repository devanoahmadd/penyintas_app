import 'package:drift/drift.dart';
import 'package:penyintas_app/core/constants/split_link.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/database/local_meta_keys.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';

abstract class SplitLocalDatasource {
  /// Riwayat (R1) — kolom + status tercatat, TANPA decode payload.
  Stream<List<SplitHeader>> watchHeaders();

  /// Ringkasan per bulan kalender (§8.1) — satu query agregat, tanpa payload.
  Stream<List<SplitMonthlySummary>> watchMonthlySummaries();

  /// Detail — (baris, tercatat); null bila baris tak ada (E13).
  Stream<(SplitModel, bool)?> watchById(String id);
  Future<SplitModel?> findById(String id);

  /// Detail (N3) — transaksi `split_{id}` beserta kategorinya, reaktif.
  Stream<TransactionModel?> watchLinkedTransaction(String splitId);

  /// S-C6 — `ORDER BY updatedAt DESC LIMIT [limit]`.
  Future<List<SplitModel>> recentByUpdatedAt(int limit);

  /// S-C7 — mode split ber-`createdAt` terbaru.
  Future<SplitMode?> latestMode();

  /// S-C7 — kategori transaksi tertaut terbaru (`sourceSplitId IS NOT NULL`).
  Future<String?> latestRecordedCategory();
  Future<bool> isExpenseCategory(String slug);

  /// Kategori expense pertama menurut `sortOrder`.
  Future<String?> firstExpenseCategory();

  /// §6.5 4b — cocok `collectionPath` PERSIS (bukan `itemId`).
  Future<bool> hasPendingSyncFor(String collectionPath);

  /// §6.5 4d — sisip bila belum ada; baris lokal TAK PERNAH ditimpa.
  Future<bool> insertIfAbsent(SplitModel model);

  /// §6.2 — hanya baris `payloadState ≠ ok`.
  Future<List<SplitModel>> rowsNeedingReevaluation();
  Future<void> setPayloadState(String id, SplitPayloadState state);

  /// Satu transaksi Drift (restore per halaman, K5c).
  Future<T> inTransaction<T>(Future<T> Function() body);

  /// V5 — watermark restore (epoch ms `serverUpdatedAt`), di `LocalMeta`
  /// sehingga tersapu bersama data. Null = belum pernah tarik penuh tuntas.
  Future<int?> readRestoreMark();
  Future<void> writeRestoreMark(int ms);
}

class SplitLocalDatasourceImpl implements SplitLocalDatasource {
  SplitLocalDatasourceImpl(this._db);
  final AppDatabase _db;

  /// `EXISTS (SELECT … FROM transactions WHERE tx_id = 'split_' || splits.id)`.
  /// Subquery ditulis ke konteks yang sama → `transactions` ikut dipantau
  /// stream (diverifikasi saat plan: drift 2.33 `_ExistsExpression`).
  Expression<bool> _tercatat() => existsQuery(
    _db.select(_db.transactions)..where(
      (t) => t.txId.equalsExp(const Constant(kSplitTxIdPrefix) + _db.splits.id),
    ),
  );

  @override
  Stream<TransactionModel?> watchLinkedTransaction(String splitId) =>
      (_db.select(_db.transactions)
            ..where((t) => t.txId.equals(splitTxIdOf(splitId))))
          .watchSingleOrNull()
          .map((r) => r == null ? null : TransactionModel.fromDrift(r));

  @override
  Stream<List<SplitMonthlySummary>> watchMonthlySummaries() {
    final s = _db.splits;
    // Pembagian INTEGER di SQLite (dua operand INTEGER) — tanpa timezone.
    final bulan = s.dayKey / const Constant(100);
    final jumlah = s.id.count();
    final bagian = s.myShare.sum();
    final talangan = CaseWhenExpression<int>(
      cases: [CaseWhen(s.paidByMe, then: s.total - s.myShare)],
      orElse: const Constant(0),
    ).sum();
    // CASE WHEN, bukan `sum(filter:)` — FILTER butuh SQLite ≥ 3.30 dan tak
    // memberi apa pun di sini.
    final belum = CaseWhenExpression<int>(
      cases: [
        CaseWhen(
          s.myShare.isBiggerThanValue(0) &
              s.payloadState.equals(SplitPayloadState.ok.code) &
              _tercatat().not(),
          then: s.myShare,
        ),
      ],
      orElse: const Constant(0),
    ).sum();
    final q = _db.selectOnly(s)
      ..addColumns([bulan, jumlah, bagian, talangan, belum])
      ..groupBy([bulan])
      ..orderBy([OrderingTerm.desc(bulan)]);
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          SplitMonthlySummary(
            monthKey: r.read(bulan)!,
            count: r.read(jumlah)!,
            myShareSum: r.read(bagian) ?? 0,
            coveredSum: r.read(talangan) ?? 0,
            unrecordedSum: r.read(belum) ?? 0,
          ),
      ],
    );
  }

  @override
  Stream<List<SplitHeader>> watchHeaders() {
    final s = _db.splits;
    final tercatat = _tercatat();
    final q = _db.selectOnly(s)
      ..addColumns([
        s.id,
        s.title,
        s.dayKey,
        s.mode,
        s.total,
        s.myShare,
        s.paidByMe,
        s.payloadState,
        s.createdAt,
        s.updatedAt,
        tercatat,
      ])
      ..orderBy([OrderingTerm.desc(s.dayKey), OrderingTerm.desc(s.createdAt)]);
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          SplitHeader(
            id: r.read(s.id)!,
            title: r.read(s.title)!,
            dayKey: r.read(s.dayKey)!,
            mode: SplitMode.fromWire(r.read(s.mode)) ?? SplitMode.equal,
            total: r.read(s.total)!,
            myShare: r.read(s.myShare)!,
            paidByMe: r.read(s.paidByMe)!,
            payloadState: SplitPayloadState.fromCode(r.read(s.payloadState)!),
            isRecorded: r.read(tercatat) ?? false,
            createdAt: r.read(s.createdAt)!,
            updatedAt: r.read(s.updatedAt)!,
          ),
      ],
    );
  }

  @override
  Stream<(SplitModel, bool)?> watchById(String id) {
    final s = _db.splits;
    final tercatat = _tercatat();
    final q = _db.select(s).join([])
      ..addColumns([tercatat])
      ..where(s.id.equals(id));
    return q.watchSingleOrNull().map(
      (r) => r == null
          ? null
          : (SplitModel.fromRow(r.readTable(s)), r.read(tercatat) ?? false),
    );
  }

  @override
  Future<SplitModel?> findById(String id) async {
    final row = await (_db.select(
      _db.splits,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : SplitModel.fromRow(row);
  }

  @override
  Future<List<SplitModel>> recentByUpdatedAt(int limit) async {
    final rows =
        await (_db.select(_db.splits)
              ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
              ..limit(limit))
            .get();
    return rows.map(SplitModel.fromRow).toList();
  }

  @override
  Future<SplitMode?> latestMode() async {
    final row =
        await (_db.select(_db.splits)
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
              ..limit(1))
            .getSingleOrNull();
    return row == null ? null : SplitMode.fromWire(row.mode);
  }

  @override
  Future<String?> latestRecordedCategory() async {
    final row =
        await (_db.select(_db.transactions)
              ..where((t) => t.sourceSplitId.isNotNull())
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
              ..limit(1))
            .getSingleOrNull();
    return row?.category;
  }

  @override
  Future<bool> isExpenseCategory(String slug) async =>
      await (_db.select(_db.categories)
            ..where((c) => c.slug.equals(slug) & c.type.equals('expense')))
          .getSingleOrNull() !=
      null;

  @override
  Future<String?> firstExpenseCategory() async {
    final row =
        await (_db.select(_db.categories)
              ..where((c) => c.type.equals('expense'))
              ..orderBy([
                (c) => OrderingTerm.asc(c.sortOrder),
                (c) => OrderingTerm.asc(c.id),
              ])
              ..limit(1))
            .getSingleOrNull();
    return row?.slug;
  }

  @override
  Future<bool> hasPendingSyncFor(String collectionPath) async =>
      (await (_db.select(_db.syncQueue)
                ..where((q) => q.collectionPath.equals(collectionPath))
                ..limit(1))
              .get())
          .isNotEmpty;

  @override
  Future<bool> insertIfAbsent(SplitModel model) async {
    if (await findById(model.id) != null) {
      return false;
    }
    await _db.into(_db.splits).insert(model.toCompanion());
    return true;
  }

  @override
  Future<List<SplitModel>> rowsNeedingReevaluation() async {
    final rows =
        await (_db.select(_db.splits)..where(
              (t) => t.payloadState.equals(SplitPayloadState.ok.code).not(),
            ))
            .get();
    return rows.map(SplitModel.fromRow).toList();
  }

  @override
  Future<void> setPayloadState(String id, SplitPayloadState state) =>
      (_db.update(_db.splits)..where((t) => t.id.equals(id))).write(
        SplitsCompanion(payloadState: Value(state.code)),
      );

  @override
  Future<T> inTransaction<T>(Future<T> Function() body) =>
      _db.transaction(body);

  @override
  Future<int?> readRestoreMark() async {
    final row =
        await (_db.select(_db.localMeta)
              ..where((m) => m.key.equals(kLocalMetaSplitRestoreMark)))
            .getSingleOrNull();
    return row == null ? null : int.tryParse(row.value);
  }

  @override
  Future<void> writeRestoreMark(int ms) => _db
      .into(_db.localMeta)
      .insertOnConflictUpdate(
        LocalMetaCompanion.insert(
          key: kLocalMetaSplitRestoreMark,
          value: '$ms',
        ),
      );
}
