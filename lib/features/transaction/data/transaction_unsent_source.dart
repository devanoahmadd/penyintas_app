import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/transaction/data/models/transaction_model.dart';

/// Transaksi yang belum terkirim, untuk dialog logout.
UnsentSource transactionUnsentSource(AppDatabase db, OutboxWriter outbox) =>
    QueuedUnsentSource(
      db: db,
      outbox: outbox,
      collection: 'transactions',
      unsentDocs: () async => {
        for (final t in await (db.select(
          db.transactions,
        )..where((t) => t.isSynced.equals(false))).get())
          t.txId: TransactionModel.fromDrift(t).toFirestore(),
      },
    );
