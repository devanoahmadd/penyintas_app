import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';

class TransactionModel {
  const TransactionModel({
    required this.id,
    required this.amount,
    required this.category,
    required this.type,
    required this.date,
    required this.isFixed,
    required this.isSynced,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.goalId,
    this.sourceBillId,
    this.sourceSplitId,
    this.goalCloudId,
    this.sourceBillCloudId,
  });

  final String id;
  final int amount;
  final String category;
  final TransactionType type;
  final String? note;
  final DateTime date;
  final bool isFixed;
  final bool isSynced;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int? goalId;

  /// Link balik ke tagihan asal — PK lokal murni, TIDAK dikirim ke Firestore
  /// (lihat `fromFirestore`/`toFirestore`: sengaja tidak menyentuh field ini).
  final int? sourceBillId;

  /// Link balik ke split asal (A3) — UUID cloud stabil, IKUT ke Firestore
  /// (beda dengan [sourceBillId]); `toFirestore` menulisnya hanya bila terisi.
  final String? sourceSplitId;

  /// Doc ID Firestore goal dan tagihan yang tertaut; diisi `withCloudLinks`.
  final String? goalCloudId;
  final String? sourceBillCloudId;

  TransactionEntity toEntity() => TransactionEntity(
    id: id,
    amount: amount,
    category: category,
    type: type,
    note: note,
    date: date,
    isFixed: isFixed,
    isSynced: isSynced,
    createdAt: createdAt,
    updatedAt: updatedAt,
    goalId: goalId,
    sourceBillId: sourceBillId,
    sourceSplitId: sourceSplitId,
    goalCloudId: goalCloudId,
    sourceBillCloudId: sourceBillCloudId,
  );

  static TransactionModel fromEntity(TransactionEntity e) => TransactionModel(
    id: e.id,
    amount: e.amount,
    category: e.category,
    type: e.type,
    note: e.note,
    date: e.date,
    isFixed: e.isFixed,
    isSynced: e.isSynced,
    createdAt: e.createdAt,
    updatedAt: e.updatedAt,
    goalId: e.goalId,
    sourceBillId: e.sourceBillId,
    sourceSplitId: e.sourceSplitId,
    goalCloudId: e.goalCloudId,
    sourceBillCloudId: e.sourceBillCloudId,
  );

  static TransactionModel fromDrift(Transaction row) => TransactionModel(
    id: row.txId,
    amount: row.amount,
    category: row.category,
    type: TransactionType.values.byName(row.type),
    note: row.note,
    date: row.date,
    isFixed: row.isFixed,
    isSynced: row.isSynced,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    goalId: row.goalId,
    sourceBillId: row.sourceBillId,
    sourceSplitId: row.sourceSplitId,
    goalCloudId: row.goalCloudId,
    sourceBillCloudId: row.sourceBillCloudId,
  );

  TransactionsCompanion toDriftCompanion() => TransactionsCompanion(
    txId: Value(id),
    amount: Value(amount),
    category: Value(category),
    type: Value(type.name),
    note: Value(note),
    date: Value(date),
    isFixed: Value(isFixed),
    isSynced: Value(isSynced),
    createdAt: Value(createdAt),
    updatedAt: Value(updatedAt),
    goalId: Value(goalId),
    sourceBillId: Value(sourceBillId),
    sourceSplitId: Value(sourceSplitId),
    goalCloudId: Value(goalCloudId),
    sourceBillCloudId: Value(sourceBillCloudId),
  );

  /// `null` pada kedua identitas cloud bisa berarti "tidak tertaut" ATAU
  /// "field-nya tidak ada di dokumen": model ini tidak membedakannya. Restore
  /// (branch 4b, spec §3.2) TIDAK BOLEH menimpa tautan lokal dengan nilai ini;
  /// field yang tidak ada harus menjadi `Value.absent()`.
  static TransactionModel fromFirestore(Map<String, dynamic> data) =>
      TransactionModel(
        id: data['id'] as String,
        amount: (data['amount'] as num?)?.toInt() ?? 0,
        // Apa adanya: slug kategori custom tidak boleh berubah jadi `other`.
        category: data['category'] as String? ?? 'other',
        type: _typeFromString(data['type'] as String? ?? 'expense'),
        note: data['note'] as String?,
        date: DateTime.parse(data['date'] as String),
        isFixed: data['isFixed'] as bool? ?? false,
        isSynced: true,
        createdAt: DateTime.parse(data['createdAt'] as String),
        updatedAt: DateTime.parse(data['updatedAt'] as String),
        sourceSplitId: data['sourceSplitId'] as String?,
        goalCloudId: data['goalCloudId'] as String?,
        sourceBillCloudId: data['sourceBillCloudId'] as String?,
      );

  Map<String, dynamic> toFirestore() => {
    'id': id,
    'amount': amount,
    'category': category,
    'type': type.name,
    'note': note,
    'date': date.toIso8601String(),
    'isFixed': isFixed,
    'isSynced': true,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    // Selalu ada, juga saat null: penggabungan (`merge`) harus bisa melepas
    // tautan. Nomor lokalnya tidak dikirim, karena tidak bermakna di HP lain.
    'goalCloudId': goalCloudId,
    'sourceBillCloudId': sourceBillCloudId,
    // §6.5 — hanya bila non-null (field DIHILANGKAN, bukan null), supaya
    // dokumen transaksi biasa identik bentuknya dengan sebelum A3.
    if (sourceSplitId != null) 'sourceSplitId': sourceSplitId,
  };

  TransactionModel copyWith({bool? isSynced}) => _salin(
    isSynced: isSynced ?? this.isSynced,
    goalId: goalId,
    goalCloudId: goalCloudId,
    sourceBillCloudId: sourceBillCloudId,
  );

  /// Mengganti seluruh tautan sekaligus. `null` = KOSONGKAN, jadi semuanya
  /// wajib diisi. [sourceBillId] tidak ikut: hitungan tantangan memakainya.
  TransactionModel withLinks({
    required int? goalId,
    required String? goalCloudId,
    required String? sourceBillCloudId,
  }) => _salin(
    isSynced: isSynced,
    goalId: goalId,
    goalCloudId: goalCloudId,
    sourceBillCloudId: sourceBillCloudId,
  );

  TransactionModel _salin({
    required bool isSynced,
    required int? goalId,
    required String? goalCloudId,
    required String? sourceBillCloudId,
  }) => TransactionModel(
    id: id,
    amount: amount,
    category: category,
    type: type,
    note: note,
    date: date,
    isFixed: isFixed,
    isSynced: isSynced,
    createdAt: createdAt,
    updatedAt: updatedAt,
    goalId: goalId,
    sourceBillId: sourceBillId,
    sourceSplitId: sourceSplitId,
    goalCloudId: goalCloudId,
    sourceBillCloudId: sourceBillCloudId,
  );

  static TransactionType _typeFromString(String s) =>
      s == 'income' ? TransactionType.income : TransactionType.expense;
}
