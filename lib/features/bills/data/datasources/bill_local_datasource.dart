import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/pending_docs.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:uuid/uuid.dart';

abstract class BillLocalDatasource {
  /// Stream bill aktif, terurut jatuh tempo terdekat dulu. Dipakai UI list
  /// & pengingat — F6: STREAM (bukan one-shot) supaya UI auto-update saat
  /// bill dibayar/dihapus/ditambah.
  Stream<List<BillEntity>> watchActive();

  /// Snapshot row → model untuk push remote (null bila id tak dikenal).
  Future<BillModel?> findById(int id);

  /// Ambil satu bill sebagai **entity domain** by id lokal (null bila tak
  /// dikenal). Beda dari [findById] yang mengembalikan BillModel tanpa id
  /// lokal — dipakai orkestrasi "tandai lunas" yang butuh id + progres.
  Future<BillEntity?> findEntityById(int id);

  /// Insert bill baru + generate UUID v4 sebagai cloudId bila model belum
  /// membawa satu. Return id lokal autoincrement — dipakai jadwal notif.
  Future<int> createBill(BillModel model);

  /// Jumlah baris yang berubah; 0 = tagihannya tidak ada. `cloudId`,
  /// `createdAt`, `installmentsPaid`, dan `status` di [model] tidak ditulis.
  Future<int> updateBill(int id, BillModel model);

  /// Id cloud tagihan ini; dibuat dan disimpan bila masih kosong.
  Future<String> ensureCloudId(int id);

  Future<void> deleteBill(int id);

  /// Mutasi pasca pembayaran (roll-forward): update dueDate + progres
  /// cicilan + status sekaligus.
  Future<void> applyPayment({
    required int id,
    required DateTime newDueDate,
    required int newInstallmentsPaid,
    required BillStatus newStatus,
  });

  /// Undo applyPayment — tulis balik nilai persis sebelum payment.
  Future<void> restorePayment({
    required int id,
    required DateTime dueDate,
    required int installmentsPaid,
    required BillStatus status,
  });

  /// Id cloud yang masih punya item antrean. Diambil SEBELUM membaca server,
  /// lalu diserahkan ke [upsertFromRemote].
  Future<Set<String>> pendingIds(String uid);

  /// Hydrate dari remote — idempoten by cloudId (skip yang sudah ada).
  /// [ensureCurrent] dipanggil terakhir di DALAM transaksi: sesi yang sudah
  /// berganti membatalkan semuanya.
  ///
  /// Dokumen yang antre sebelum tarikan ([pendingBefore]) ATAU sekarang
  /// dilewati: jawaban server belum memuat perubahan itu, jadi menulisnya
  /// memunculkan lagi yang sudah dihapus.
  Future<void> upsertFromRemote(
    List<BillModel> models, {
    required String uid,
    required Set<String> pendingBefore,
    required void Function() ensureCurrent,
  });

  Future<bool> hasAnyBills();
}

class BillLocalDatasourceImpl implements BillLocalDatasource {
  BillLocalDatasourceImpl(this._db);
  final AppDatabase _db;

  static const _uuid = Uuid();

  /// Map baris Drift → entity domain. Tak bisa lewat BillModel karena
  /// BillModel sengaja tidak membawa `id` lokal (identitas lintas-device
  /// satu-satunya adalah cloudId).
  BillEntity _rowToEntity(Bill row) => BillEntity(
    id: row.id,
    cloudId: row.cloudId,
    name: row.name,
    estimatedAmount: row.estimatedAmount,
    category: row.category,
    isFixedNeed: row.isFixedNeed,
    notes: row.notes,
    dueDate: row.dueDate,
    recurrence: Recurrence.values.byName(row.recurrence),
    installmentTotal: row.installmentTotal,
    installmentsPaid: row.installmentsPaid,
    recurrenceEndDate: row.recurrenceEndDate,
    dueDayOfMonth: row.dueDayOfMonth,
    reminderDaysBefore: row.reminderDaysBefore,
    reminderEnabled: row.reminderEnabled,
    status: BillStatus.values.byName(row.status),
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );

  @override
  Stream<List<BillEntity>> watchActive() =>
      (_db.select(_db.bills)
            ..where((b) => b.status.equals(BillStatus.active.name))
            ..orderBy([
              (b) =>
                  OrderingTerm(expression: b.dueDate, mode: OrderingMode.asc),
            ]))
          .watch()
          .map((rows) => rows.map(_rowToEntity).toList());

  @override
  Future<BillModel?> findById(int id) async {
    final row = await (_db.select(
      _db.bills,
    )..where((b) => b.id.equals(id))).getSingleOrNull();
    return row == null ? null : BillModel.fromRow(row);
  }

  @override
  Future<BillEntity?> findEntityById(int id) async {
    final row = await (_db.select(
      _db.bills,
    )..where((b) => b.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToEntity(row);
  }

  @override
  Future<int> createBill(BillModel model) {
    final cloudId = model.cloudId ?? _uuid.v4();
    return _db
        .into(_db.bills)
        .insert(model.toCompanion().copyWith(cloudId: Value(cloudId)));
  }

  @override
  Future<int> updateBill(int id, BillModel model) =>
      (_db.update(_db.bills)..where((b) => b.id.equals(id))).write(
        model.toCompanion().copyWith(
          cloudId: const Value.absent(),
          createdAt: const Value.absent(),
          installmentsPaid: const Value.absent(),
          status: const Value.absent(),
        ),
      );

  @override
  Future<String> ensureCloudId(int id) async {
    final ada = (await findById(id))?.cloudId;
    if (ada != null && ada.isNotEmpty) return ada;
    final baru = _uuid.v4();
    await (_db.update(_db.bills)..where((b) => b.id.equals(id))).write(
      BillsCompanion(cloudId: Value(baru)),
    );
    return baru;
  }

  @override
  Future<void> deleteBill(int id) =>
      (_db.delete(_db.bills)..where((b) => b.id.equals(id))).go();

  @override
  Future<void> applyPayment({
    required int id,
    required DateTime newDueDate,
    required int newInstallmentsPaid,
    required BillStatus newStatus,
  }) => (_db.update(_db.bills)..where((b) => b.id.equals(id))).write(
    BillsCompanion(
      dueDate: Value(newDueDate),
      installmentsPaid: Value(newInstallmentsPaid),
      status: Value(newStatus.name),
      updatedAt: Value(DateTime.now()),
    ),
  );

  @override
  Future<void> restorePayment({
    required int id,
    required DateTime dueDate,
    required int installmentsPaid,
    required BillStatus status,
  }) => (_db.update(_db.bills)..where((b) => b.id.equals(id))).write(
    BillsCompanion(
      dueDate: Value(dueDate),
      installmentsPaid: Value(installmentsPaid),
      status: Value(status.name),
      updatedAt: Value(DateTime.now()),
    ),
  );

  static String _koleksi(String uid) => 'users/$uid/bills';

  @override
  Future<Set<String>> pendingIds(String uid) =>
      pendingDocIds(_db, _koleksi(uid));

  @override
  Future<void> upsertFromRemote(
    List<BillModel> models, {
    required String uid,
    required Set<String> pendingBefore,
    required void Function() ensureCurrent,
  }) async {
    await _db.transaction(() async {
      final lewati = {...pendingBefore, ...await pendingIds(uid)};
      for (final model in models) {
        if (model.cloudId == null || lewati.contains(model.cloudId)) continue;
        final existing = await (_db.select(
          _db.bills,
        )..where((b) => b.cloudId.equals(model.cloudId!))).getSingleOrNull();
        if (existing == null) {
          await _db.into(_db.bills).insert(model.toCompanion());
        }
      }
      ensureCurrent();
    });
  }

  @override
  Future<bool> hasAnyBills() async {
    final row = await (_db.select(_db.bills)..limit(1)).getSingleOrNull();
    return row != null;
  }
}
