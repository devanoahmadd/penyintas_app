import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:penyintas_app/features/split/data/datasources/split_local_datasource.dart';
import 'package:penyintas_app/features/split/data/datasources/split_remote_datasource.dart';
import 'package:penyintas_app/features/split/data/repositories/split_ledger_writer.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_request.dart';
import 'package:penyintas_app/features/split/domain/repositories/split_repository.dart';
import 'package:penyintas_app/features/split/domain/usecases/commit_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/delete_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_name_suggestions.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/preview_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/record_my_share.dart';
import 'package:penyintas_app/features/split/domain/usecases/undo_delete_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_splits.dart';

import 'split_di_harness.dart';

void main() {
  test(
    'T13.12 · registerSplit: data layer & usecase lazySingleton (dua resolve = instance sama)',
    () {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final g = siapkanGetIt(db);
      expect(identical(g<SplitRepository>(), g<SplitRepository>()), isTrue);
      expect(identical(g<SplitLedgerWriter>(), g<SplitLedgerWriter>()), isTrue);
      expect(identical(g<CommitSaveSplit>(), g<CommitSaveSplit>()), isTrue);
    },
  );

  test(
    'T13.13 · injection_container memanggil registerSplit(sl) dan mendaftarkan SessionGuard',
    () {
      final sumber = File(
        'lib/core/di/injection_container.dart',
      ).readAsStringSync();
      expect(sumber, contains('registerSplit(sl)'));
      expect(sumber, contains('SessionGuard(db: sl(), auth: sl())'));
    },
  );
  // ── Tambahan di luar brief ──

  test(
    'T13.40 · setiap registrasi split = lazySingleton (dua resolve = instance sama)',
    () {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final g = siapkanGetIt(db);
      final resolver = <String, Object Function()>{
        'SplitLocalDatasource': () => g<SplitLocalDatasource>(),
        'SplitRemoteDatasource': () => g<SplitRemoteDatasource>(),
        'SplitLedgerWriter': () => g<SplitLedgerWriter>(),
        'SplitRepository': () => g<SplitRepository>(),
        'PreviewSaveSplit': () => g<PreviewSaveSplit>(),
        'CommitSaveSplit': () => g<CommitSaveSplit>(),
        'WatchSplits': () => g<WatchSplits>(),
        'WatchSplit': () => g<WatchSplit>(),
        'DeleteSplit': () => g<DeleteSplit>(),
        'UndoDeleteSplit': () => g<UndoDeleteSplit>(),
        'RecordMyShare': () => g<RecordMyShare>(),
        'GetNameSuggestions': () => g<GetNameSuggestions>(),
        'GetSplitDefaults': () => g<GetSplitDefaults>(),
      };
      for (final e in resolver.entries) {
        expect(identical(e.value(), e.value()), isTrue, reason: e.key);
      }
    },
  );

  test(
    'T13.41 · rantai DI utuh: commitSave via repository GetIt menulis ke db yang sama dan memanggil SyncService.requestFlush',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final auth = SplitMockAuth();
      final user = SplitMockUser();
      when(() => user.uid).thenReturn('u1');
      when(() => auth.currentUser).thenReturn(user);
      final sync = SplitMockSync();
      when(() => sync.requestFlush()).thenAnswer((_) async {});
      final g = siapkanGetIt(db, auth: auth, sync: sync);
      final r = await g<SplitRepository>().commitSave(
        const SplitSaveRequest(
          id: 's1',
          title: 'Warung',
          dayKey: 20200101,
          draft: SplitDraft(
            mode: SplitMode.equal,
            participants: [
              SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
              SplitParticipant(
                id: 'p2',
                name: 'Raka',
                isMe: false,
                sharing: true,
              ),
            ],
            payerId: 'p1',
            equalTotal: 20000,
          ),
          displayName: null,
        ),
      );
      expect(r.isRight(), isTrue);
      expect(r.getOrElse(() => throw StateError('')), isA<SplitSaveOk>());
      expect((await db.select(db.splits).get()).map((e) => e.id), ['s1']);
      verify(() => sync.requestFlush()).called(1);
    },
  );

  test(
    'T13.42 · registerSplit(sl) dipanggil sebagai pernyataan aktif di dalam init(), bukan sekadar muncul di teks',
    () {
      final sumber = File(
        'lib/core/di/injection_container.dart',
      ).readAsStringSync();
      final awal = sumber.indexOf('Future<void> init(');
      final akhir = sumber.indexOf('void _registerExternal(');
      expect(awal, isNonNegative);
      expect(akhir, greaterThan(awal));
      final badan = sumber.substring(awal, akhir);
      expect(
        RegExp(r'^\s*registerSplit\(sl\);', multiLine: true).hasMatch(badan),
        isTrue,
      );
    },
  );
}
