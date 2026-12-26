import 'package:drift/drift.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';
import 'package:uuid/uuid.dart';

/// Isi identitas cloud dari nomor lokal. Dipanggil di dalam transaksi
/// penulisannya: tagihan yang belum punya id diberi UUID di sini, dan setiap
/// pembayaran memang ikut mengantrekan tagihannya.
///
/// Nomor lokal yang kosong, atau yang barisnya tidak ada di HP ini, tidak
/// menghapus identitas cloud yang sudah dibawa [model].
Future<TransactionModel> withCloudLinks(
  AppDatabase db,
  TransactionModel model, {
  void Function(Object error, StackTrace stack)? recordError,
}) async {
  var goalId = model.goalId;
  var goalCloudId = model.goalCloudId;
  if (goalId != null) {
    final goal = await cloudIdOfGoal(db, goalId, recordError: recordError);
    if (goal.exists) {
      goalCloudId = goal.cloudId;
    } else {
      goalId = null;
    }
  }
  return model.withLinks(
    goalId: goalId,
    goalCloudId: goalCloudId,
    sourceBillCloudId: await _cloudIdOfBill(db, model),
  );
}

/// Identitas cloud goal [goalId]. Goal tanpa id cloud TIDAK diberi UUID:
/// goalnya tidak ikut terkirim, jadi tautannya akan menunjuk dokumen yang
/// tidak ada. Sejak skema v13 semua goal punya id, jadi itu dicatat.
Future<({bool exists, String? cloudId})> cloudIdOfGoal(
  AppDatabase db,
  int goalId, {
  void Function(Object error, StackTrace stack)? recordError,
}) async {
  final goal = await (db.select(
    db.goals,
  )..where((g) => g.id.equals(goalId))).getSingleOrNull();
  if (goal == null) return (exists: false, cloudId: null);
  final cloudId = goal.firestoreId;
  if (cloudId != null && cloudId.isNotEmpty) {
    return (exists: true, cloudId: cloudId);
  }
  (recordError ?? _keCrashlytics)(
    StateError('goal tertaut tanpa id cloud'),
    StackTrace.current,
  );
  return (exists: true, cloudId: null);
}

Future<String?> _cloudIdOfBill(AppDatabase db, TransactionModel model) async {
  final billId = model.sourceBillId;
  if (billId == null) return model.sourceBillCloudId;
  final bill = await (db.select(
    db.bills,
  )..where((b) => b.id.equals(billId))).getSingleOrNull();
  if (bill == null) return model.sourceBillCloudId;
  final cloudId = bill.cloudId;
  if (cloudId != null && cloudId.isNotEmpty) return cloudId;
  final baru = const Uuid().v4();
  await (db.update(db.bills)..where((b) => b.id.equals(billId))).write(
    BillsCompanion(cloudId: Value(baru)),
  );
  return baru;
}

void _keCrashlytics(Object e, StackTrace s) {
  try {
    FirebaseCrashlytics.instance.recordError(e, s);
  } catch (_) {}
}
