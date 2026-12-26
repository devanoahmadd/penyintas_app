import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/sync/outbox_writer.dart';
import 'package:penyintas_app/core/sync/unsent_changes.dart';
import 'package:penyintas_app/features/challenge/data/datasources/challenge_local_datasource.dart';
import 'package:penyintas_app/features/challenge/data/models/challenge_model.dart';

/// Tantangan yang belum terkirim, untuk dialog logout.
UnsentSource challengeUnsentSource(AppDatabase db, OutboxWriter outbox) =>
    QueuedUnsentSource(
      db: db,
      outbox: outbox,
      collection: 'challenges',
      unsentDocs: () async => {
        for (final c in await ChallengeLocalDatasourceImpl(db).pendingRows())
          '${c.weekKey}': ChallengeModel.fromRow(c).toFirestore(),
      },
    );
