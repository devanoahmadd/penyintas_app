import 'package:drift/drift.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_cycle.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_limit_entity.dart';

class BudgetLimitModel extends BudgetLimitEntity {
  const BudgetLimitModel({
    required super.id,
    required super.category,
    required super.limitAmount,
    required super.cycleType,
    required super.isEnabled,
    required super.updatedAt,
  });

  factory BudgetLimitModel.fromRow(BudgetLimit row) => BudgetLimitModel(
    id: row.id,
    category: row.category,
    limitAmount: row.limitAmount,
    cycleType: row.cycleType, // BudgetCycleConverter sudah handle konversi
    isEnabled: row.isEnabled,
    updatedAt: row.updatedAt,
  );

  factory BudgetLimitModel.fromEntity(BudgetLimitEntity entity) =>
      BudgetLimitModel(
        id: entity.id,
        category: entity.category,
        limitAmount: entity.limitAmount,
        cycleType: entity.cycleType,
        isEnabled: entity.isEnabled,
        updatedAt: entity.updatedAt,
      );

  BudgetLimitsCompanion toCompanion() => BudgetLimitsCompanion(
    id: id == 0 ? const Value.absent() : Value(id),
    category: Value(category),
    limitAmount: Value(limitAmount),
    cycleType: Value(cycleType), // Value<BudgetCycle> — converter handle
    isEnabled: Value(isEnabled),
    updatedAt: Value(updatedAt),
  );

  /// [slug] = ID dokumen; field `category` di dalam isi tidak dipakai.
  /// Melempar bila isi pokoknya rusak, sedangkan field pelengkap memakai nilai
  /// bawaan.
  factory BudgetLimitModel.fromFirestore(
    String slug,
    Map<String, dynamic> data,
  ) {
    final nominal = data['limitAmount'];
    final isEnabled = data['isEnabled'];
    if (nominal is! num || !nominal.isFinite || nominal < 0) {
      throw const FormatException('limitAmount');
    }
    if (isEnabled is! bool) throw const FormatException('isEnabled');
    return BudgetLimitModel(
      id: 0,
      category: slug,
      limitAmount: nominal.toInt(),
      cycleType: BudgetCycle.values.firstWhere(
        (c) => c.name == data['cycleType'],
        orElse: () => BudgetCycle.cycle,
      ),
      isEnabled: isEnabled,
      updatedAt: _waktu(data['updatedAt']),
    );
  }

  /// Epoch 0 bila tidak terbaca, bukan waktu sekarang: data rusak tidak boleh
  /// tampak sebagai yang terbaru.
  static DateTime _waktu(Object? ms) {
    const batas = 8640000000000000; // rentang DateTime
    return DateTime.fromMillisecondsSinceEpoch(
      ms is int && ms.abs() <= batas ? ms : 0,
    );
  }

  Map<String, dynamic> toFirestore() => {
    'category': category,
    'limitAmount': limitAmount,
    'cycleType': cycleType.name, // serialisasi sebagai string untuk Firestore
    'isEnabled': isEnabled,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };
}
