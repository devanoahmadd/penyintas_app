import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/streak/data/datasources/streak_local_datasource.dart';
import 'package:penyintas_app/features/streak/data/models/streak_mark_model.dart';

/// Penanda streak yang belum terkirim, untuk dialog logout. Baris
/// `viaClockCorrection` memang tidak pernah dikirim, jadi tidak ikut.
UnsentSource streakUnsentSource(AppDatabase db, OutboxWriter outbox) =>
    QueuedUnsentSource(
      db: db,
      outbox: outbox,
      collection: 'streak_marks',
      unsentDocs: () async => {
        for (final m in await StreakLocalDatasourceImpl(db).readUnsyncedMarks())
          '${m.dayKey}': StreakMarkModel(
            dayKey: m.dayKey,
            markedAt: m.markedAt,
            timezone: m.timezone,
          ).toFirestore(updatedAtMs: DateTime.now().millisecondsSinceEpoch),
      },
    );
