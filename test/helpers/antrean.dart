import 'package:penyintas_app/core/database/app_database.dart';

/// Sisipkan satu item antrean ber-path penuh, lewat Drift sungguhan.
Future<void> sisipAntrean(
  AppDatabase db,
  String path,
  SyncOperation op, {
  String data = '{}',
}) => db
    .into(db.syncQueue)
    .insert(
      SyncQueueCompanion.insert(
        itemId: path.split('/').last,
        collectionPath: path,
        data: data,
        operation: op,
        createdAt: DateTime(2026, 9, 1),
      ),
    );
