import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/core/network/network_info.dart';
import 'package:penyintas_app/core/session/session_guard.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';
import 'package:penyintas_app/features/split/data/datasources/split_remote_datasource.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/data/repositories/split_repository_impl.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/usecases/commit_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/preview_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Net extends Mock implements NetworkInfo {}

class _Remote extends Mock implements SplitRemoteDatasource {}

class _Prefs extends Mock implements PreferencesRepository {}

class _Defaults extends Mock implements GetSplitDefaults {}

/// I2 — editor sungguhan + writer sungguhan (Drift memori): apa yang dinilai
/// sah di layar harus benar-benar tersimpan.
void main() {
  late AppDatabase db;
  late SplitEditorBloc bloc;

  setUpAll(() => registerFallbackValue(const NoParams()));
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final auth = _Auth();
    final user = _User();
    when(() => user.uid).thenReturn('u1');
    when(() => auth.currentUser).thenReturn(user);
    final prefs = _Prefs();
    when(() => prefs.read()).thenAnswer(
      (_) async => PreferencesEntity.defaults.copyWith(displayName: 'Devano'),
    );
    final defaults = _Defaults();
    when(() => defaults(any())).thenAnswer(
      (_) async => const Right(
        SplitDefaults(mode: SplitMode.itemized, category: 'food'),
      ),
    );
    final clock = FixedClock(DateTime(2026, 9, 24, 19, 30));
    final session = SessionGuard(db: db, auth: auth);
    final repo = SplitRepositoryImpl(
      local: SplitLocalDatasourceImpl(db),
      remote: _Remote(),
      writer: SplitLedgerWriter(
        db: db,
        session: session,
        clock: clock,
        requestFlush: () async {},
      ),
      network: _Net(),
      session: session,
    );
    bloc = SplitEditorBloc(
      getDefaults: defaults,
      watchSplit: WatchSplit(repo),
      preferences: prefs,
      clock: clock,
      previewSave: PreviewSaveSplit(repo, prefs),
      commitSave: CommitSaveSplit(repo, prefs),
    )..add(const SplitEditorOpened());
    await bloc.stream.firstWhere((s) => s.status == SplitEditorStatus.editing);
  });
  tearDown(() async {
    await bloc.close();
    await db.close();
  });

  test(
    'I2 · PPN 50% + Total di struk = hitungan → tersimpan; total = override; bp 0; payload lolos codec',
    () async {
      bloc
        ..add(const SplitPersonAdded('Raka'))
        ..add(const SplitItemAdded('nasi', 100000))
        ..add(const SplitItemAssigneeToggled('i0', 'p0'))
        ..add(const SplitItemAssigneeToggled('i0', 'p1'))
        ..add(const SplitTaxChanged(5000))
        ..add(const SplitTotalOverrideChanged(150000));
      await pumpEventQueue();
      expect(bloc.state.result.helperTotal, 150000); // prasyarat
      expect(bloc.state.canSave, isTrue);

      bloc.add(const SplitSaveRequested());
      await bloc.stream
          .firstWhere((s) => s.status != SplitEditorStatus.saving)
          .timeout(const Duration(seconds: 5));
      expect(bloc.state.status, SplitEditorStatus.saved);

      final row = await db.select(db.splits).getSingle();
      expect([row.total, row.myShare], [150000, 75000]);
      final baca = SplitPayloadCodec.decode(
        jsonDecode(row.payload) as Map<String, dynamic>,
        columns: SplitColumns(
          mode: row.mode,
          paidByMe: row.paidByMe,
          total: row.total,
          myShare: row.myShare,
        ),
      );
      final d = (baca as SplitDecodeOk).payload.draft;
      expect([d.totalOverride, d.taxBp, d.serviceBp], [150000, 0, 0]);
    },
  );

  // Writer tak tahu ada persen tak terbaca: total tersimpan harus tetap sama
  // dengan yang ditampilkan, apa pun bp sah terakhirnya.
  for (final (bp, total, bpSimpan) in [
    (1100, 111000, 1100), // = hitungan, bp dalam rentang
    (1100, 120000, 1100), // ≠ hitungan
    (5000, 150000, 0), // = hitungan, bp di luar rentang
    (5000, 120000, 0),
  ]) {
    test(
      'M12 · persen tak terbaca (bp sah terakhir $bp) + total $total → tersimpan = yang ditampilkan',
      () async {
        bloc
          ..add(const SplitPersonAdded('Raka'))
          ..add(const SplitItemAdded('nasi', 100000))
          ..add(const SplitItemAssigneeToggled('i0', 'p0'))
          ..add(const SplitItemAssigneeToggled('i0', 'p1'))
          ..add(SplitTaxChanged(bp))
          ..add(const SplitTaxInputRejected())
          ..add(SplitTotalOverrideChanged(total));
        await pumpEventQueue();
        expect(bloc.state.canSave, isTrue);
        final tampil = bloc.state.result;
        expect(tampil.grandTotal, total);

        bloc.add(const SplitSaveRequested());
        await bloc.stream
            .firstWhere((s) => s.status != SplitEditorStatus.saving)
            .timeout(const Duration(seconds: 5));
        expect(bloc.state.status, SplitEditorStatus.saved);
        final row = await db.select(db.splits).getSingle();
        expect([row.total, row.myShare], [tampil.grandTotal, tampil.myShare]);
        final payload = jsonDecode(row.payload) as Map<String, dynamic>;
        expect(payload['taxBp'], bpSimpan);
      },
    );
  }
}
