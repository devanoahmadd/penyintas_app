import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/pending_docs.dart';
import 'package:penyintas_app/features/goal/data/models/goal_model.dart';
import 'package:penyintas_app/features/goal/domain/entities/goal_entity.dart';
import 'package:penyintas_app/features/transaction/data/datasources/transaction_links.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:uuid/uuid.dart';

abstract class GoalLocalDatasource {
  Future<List<GoalEntity>> loadGoals();

  /// Insert goal baru + generate UUID v4 sebagai firestoreId.
  /// Return model tersimpan — dipakai repository untuk push/queue remote.
  Future<GoalModel> createGoal({
    required String title,
    required int targetAmount,
    required DateTime targetDate,
  });

  /// Jumlah transaksi yang berubah; 0 = transaksi atau goalnya tidak ada.
  /// Transaksinya ditandai belum terkirim.
  Future<int> linkTransaction({required String txId, required int goalId});
  Future<int> unlinkTransaction(String txId);

  /// Isi dokumen cloud transaksi [txId], dibaca dari barisnya.
  Future<Map<String, dynamic>> transactionData(String txId);
  Future<void> completeGoal(int goalId);
  Future<void> deleteGoal(int goalId);

  /// Snapshot row → model untuk push remote (null bila id tak dikenal).
  Future<GoalModel?> findById(int goalId);

  /// firestoreId milik goal (null bila id tak dikenal).
  Future<String?> firestoreIdOf(int goalId);

  /// Id cloud goal ini; dibuat dan disimpan bila masih kosong.
  Future<String> ensureFirestoreId(int goalId);

  Future<bool> hasAnyGoals();

  /// Id cloud yang masih punya item antrean. Diambil SEBELUM membaca server,
  /// lalu diserahkan ke [upsertFromRemote].
  Future<Set<String>> pendingIds(String uid);

  /// Hydrate dari remote — idempoten by firestoreId (skip yang sudah ada).
  /// [ensureCurrent] dipanggil terakhir di DALAM transaksi: sesi yang sudah
  /// berganti membatalkan semuanya.
  ///
  /// Dokumen yang antre sebelum tarikan ([pendingBefore]) ATAU sekarang
  /// dilewati: jawaban server belum memuat perubahan itu, jadi menulisnya
  /// memunculkan lagi yang sudah dihapus.
  Future<void> upsertFromRemote(
    List<GoalModel> models, {
    required String uid,
    required Set<String> pendingBefore,
    required void Function() ensureCurrent,
  });
}

class GoalLocalDatasourceImpl implements GoalLocalDatasource {
  GoalLocalDatasourceImpl(this._db);
  final AppDatabase _db;

  @override
  Future<List<GoalEntity>> loadGoals() async {
    final goals =
        await (_db.select(_db.goals)..orderBy([
              (g) => OrderingTerm(
                expression: g.createdAt,
                mode: OrderingMode.desc,
              ),
            ]))
            .get();

    return Future.wait(
      goals.map((goal) async {
        // savedAmount = SUM amount dari transaksi income yang dikaitkan ke goal ini
        final sumExp = _db.transactions.amount.sum();
        final query = _db.selectOnly(_db.transactions)
          ..addColumns([sumExp])
          ..where(
            _db.transactions.goalId.equals(goal.id) &
                _db.transactions.amount.isBiggerThanValue(0),
          );
        final savedAmount = await query
            .map((row) => row.read(sumExp) ?? 0)
            .getSingle();

        return GoalEntity(
          id: goal.id,
          title: goal.title,
          targetAmount: goal.targetAmount,
          savedAmount: savedAmount,
          targetDate: goal.targetDate,
          isCompleted: goal.isCompleted,
          createdAt: goal.createdAt,
        );
      }),
    );
  }

  static const _uuid = Uuid();

  @override
  Future<GoalModel> createGoal({
    required String title,
    required int targetAmount,
    required DateTime targetDate,
  }) async {
    final now = DateTime.now();
    final firestoreId = _uuid.v4();
    await _db
        .into(_db.goals)
        .insert(
          GoalsCompanion(
            title: Value(title),
            targetAmount: Value(targetAmount),
            targetDate: Value(targetDate),
            isCompleted: const Value(false),
            createdAt: Value(now),
            updatedAt: Value(now),
            firestoreId: Value(firestoreId),
          ),
        );
    return GoalModel(
      firestoreId: firestoreId,
      title: title,
      targetAmount: targetAmount,
      targetDate: targetDate,
      isCompleted: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<int> linkTransaction({
    required String txId,
    required int goalId,
  }) async {
    final goal = await cloudIdOfGoal(_db, goalId);
    if (!goal.exists) return 0;
    return _tulisTautan(txId, goalId, goal.cloudId);
  }

  @override
  Future<int> unlinkTransaction(String txId) => _tulisTautan(txId, null, null);

  Future<int> _tulisTautan(String txId, int? goalId, String? goalCloudId) =>
      (_db.update(_db.transactions)..where((t) => t.txId.equals(txId))).write(
        TransactionsCompanion(
          goalId: Value(goalId),
          goalCloudId: Value(goalCloudId),
          updatedAt: Value(DateTime.now()),
          isSynced: const Value(false),
        ),
      );

  @override
  Future<Map<String, dynamic>> transactionData(String txId) async {
    final row = await (_db.select(
      _db.transactions,
    )..where((t) => t.txId.equals(txId))).getSingle();
    return TransactionModel.fromDrift(row).toFirestore();
  }

  @override
  Future<void> completeGoal(int goalId) =>
      (_db.update(_db.goals)..where((g) => g.id.equals(goalId))).write(
        GoalsCompanion(
          isCompleted: const Value(true),
          updatedAt: Value(DateTime.now()),
        ),
      );

  @override
  Future<void> deleteGoal(int goalId) async {
    // Lepas semua transaksi yang terkait dulu, termasuk yang baru punya
    // identitas cloud-nya. `updatedAt`, `isSynced`, dan antrean tidak disentuh.
    final cloudId = await firestoreIdOf(goalId);
    await (_db.update(_db.transactions)..where(
          (t) => cloudId == null || cloudId.isEmpty
              ? t.goalId.equals(goalId)
              : t.goalId.equals(goalId) | t.goalCloudId.equals(cloudId),
        ))
        .write(
          const TransactionsCompanion(
            goalId: Value(null),
            goalCloudId: Value(null),
          ),
        );
    // Hapus goal
    await (_db.delete(_db.goals)..where((g) => g.id.equals(goalId))).go();
  }

  @override
  Future<GoalModel?> findById(int goalId) async {
    final row = await (_db.select(
      _db.goals,
    )..where((g) => g.id.equals(goalId))).getSingleOrNull();
    return row == null ? null : GoalModel.fromRow(row);
  }

  @override
  Future<String?> firestoreIdOf(int goalId) async {
    final row = await (_db.select(
      _db.goals,
    )..where((g) => g.id.equals(goalId))).getSingleOrNull();
    return row?.firestoreId;
  }

  @override
  Future<String> ensureFirestoreId(int goalId) async {
    final ada = await firestoreIdOf(goalId);
    if (ada != null && ada.isNotEmpty) return ada;
    final baru = _uuid.v4();
    await (_db.update(_db.goals)..where((g) => g.id.equals(goalId))).write(
      GoalsCompanion(firestoreId: Value(baru)),
    );
    return baru;
  }

  @override
  Future<bool> hasAnyGoals() async {
    final row = await (_db.select(_db.goals)..limit(1)).getSingleOrNull();
    return row != null;
  }

  static String _koleksi(String uid) => 'users/$uid/goals';

  @override
  Future<Set<String>> pendingIds(String uid) =>
      pendingDocIds(_db, _koleksi(uid));

  @override
  Future<void> upsertFromRemote(
    List<GoalModel> models, {
    required String uid,
    required Set<String> pendingBefore,
    required void Function() ensureCurrent,
  }) async {
    await _db.transaction(() async {
      final lewati = {...pendingBefore, ...await pendingIds(uid)};
      for (final model in models) {
        if (lewati.contains(model.firestoreId)) continue;
        final existing =
            await (_db.select(_db.goals)
                  ..where((g) => g.firestoreId.equals(model.firestoreId)))
                .getSingleOrNull();
        if (existing == null) {
          await _db.into(_db.goals).insert(model.toCompanion());
        }
      }
      ensureCurrent();
    });
  }
}
