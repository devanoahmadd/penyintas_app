import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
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
import 'package:penyintas_app/features/split/domain/usecases/split_save_params.dart';
import 'package:penyintas_app/features/split/domain/usecases/undo_delete_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_splits.dart';

class _Repo extends Mock implements SplitRepository {}

class _Prefs extends Mock implements PreferencesRepository {}

class _FakeReq extends Fake implements SplitSaveRequest {}

class _FakeSnapshot extends Fake implements DeletedSplitSnapshot {}

const _params = SplitSaveParams(
  id: 's1',
  title: 'Warung',
  dayKey: 20260924,
  draft: SplitDraft(
    mode: SplitMode.equal,
    participants: [
      SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
      SplitParticipant(id: 'p2', name: 'Raka', isMe: false, sharing: true),
    ],
    payerId: 'p1',
    equalTotal: 20000,
  ),
);

void main() {
  setUpAll(() => registerFallbackValue(_FakeReq()));

  test(
    'T13.10 · CommitSaveSplit mengisi displayName dari PreferencesRepository',
    () async {
      final repo = _Repo();
      final prefs = _Prefs();
      when(() => prefs.read()).thenAnswer(
        (_) async => PreferencesEntity.defaults.copyWith(displayName: 'Devano'),
      );
      when(
        () => repo.commitSave(any()),
      ).thenAnswer((_) async => const Right(SplitSaveOk()));
      await CommitSaveSplit(repo, prefs)(_params);
      final req =
          verify(() => repo.commitSave(captureAny())).captured.single
              as SplitSaveRequest;
      expect(req.displayName, 'Devano');
      expect(req.id, 's1');
    },
  );

  test(
    'T13.11 · prefs gagal dibaca → displayName null, simpan tetap dipanggil',
    () async {
      final repo = _Repo();
      final prefs = _Prefs();
      when(() => prefs.read()).thenThrow(StateError('db'));
      when(
        () => repo.commitSave(any()),
      ).thenAnswer((_) async => const Right(SplitSaveOk()));
      await CommitSaveSplit(repo, prefs)(_params);
      final req =
          verify(() => repo.commitSave(captureAny())).captured.single
              as SplitSaveRequest;
      expect(req.displayName, isNull);
    },
  );
  // ── Tambahan di luar brief: tiap usecase meneruskan SEMUA argumennya. ──

  const lengkap = SplitSaveParams(
    id: 's9',
    title: 'Kopi',
    dayKey: 20260101,
    draft: SplitDraft(
      mode: SplitMode.equal,
      participants: [
        SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
        SplitParticipant(id: 'p2', name: 'Sinta', isMe: false, sharing: true),
      ],
      payerId: 'p2',
      equalTotal: 50000,
    ),
    deleteRecordIfZero: true,
  );
  final reqLengkap = SplitSaveRequest(
    id: 's9',
    title: 'Kopi',
    dayKey: 20260101,
    draft: lengkap.draft,
    displayName: 'Devano',
    deleteRecordIfZero: true,
  );

  test(
    'T13.30 · CommitSaveSplit meneruskan seluruh field params + displayName ke commitSave',
    () async {
      final repo = _Repo();
      final prefs = _Prefs();
      when(() => prefs.read()).thenAnswer(
        (_) async => PreferencesEntity.defaults.copyWith(displayName: 'Devano'),
      );
      when(
        () => repo.commitSave(any()),
      ).thenAnswer((_) async => const Right(SplitSaveOk()));
      await CommitSaveSplit(repo, prefs)(lengkap);
      verify(() => repo.commitSave(reqLengkap)).called(1);
      verifyNever(() => repo.previewSave(any()));
    },
  );

  test(
    'T13.31 · PreviewSaveSplit memanggil previewSave (bukan commitSave) dengan request lengkap',
    () async {
      final repo = _Repo();
      final prefs = _Prefs();
      when(() => prefs.read()).thenAnswer(
        (_) async => PreferencesEntity.defaults.copyWith(displayName: 'Devano'),
      );
      when(
        () => repo.previewSave(any()),
      ).thenAnswer((_) async => const Right(SplitSaveNeedsConfirm(30000)));
      final r = await PreviewSaveSplit(repo, prefs)(lengkap);
      expect(
        r,
        const Right<Failure, SplitSaveOutcome>(SplitSaveNeedsConfirm(30000)),
      );
      verify(() => repo.previewSave(reqLengkap)).called(1);
      verifyNever(() => repo.commitSave(any()));
    },
  );

  test(
    'T13.32 · PreviewSaveSplit: prefs gagal dibaca → displayName null, tetap dipanggil',
    () async {
      final repo = _Repo();
      final prefs = _Prefs();
      when(() => prefs.read()).thenThrow(StateError('db'));
      when(
        () => repo.previewSave(any()),
      ).thenAnswer((_) async => const Right(SplitSaveOk()));
      await PreviewSaveSplit(repo, prefs)(_params);
      final req =
          verify(() => repo.previewSave(captureAny())).captured.single
              as SplitSaveRequest;
      expect(req.displayName, isNull);
    },
  );

  test(
    'T13.33 · CommitSaveSplit mengembalikan Left repository apa adanya',
    () async {
      final repo = _Repo();
      final prefs = _Prefs();
      when(
        () => prefs.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(
        () => repo.commitSave(any()),
      ).thenAnswer((_) async => const Left(CacheFailure()));
      expect(
        await CommitSaveSplit(repo, prefs)(_params),
        const Left<Failure, SplitSaveOutcome>(CacheFailure()),
      );
    },
  );

  test(
    'T13.34 · WatchSplits & WatchSplit meneruskan stream (dan id) repository',
    () async {
      final repo = _Repo();
      when(
        () => repo.watchSplits(),
      ).thenAnswer((_) => Stream.value(const Right(<SplitHeader>[])));
      when(
        () => repo.watchSplit('s9'),
      ).thenAnswer((_) => Stream.value(const Right(SplitMissing())));
      expect(
        await WatchSplits(repo)(const NoParams()).first,
        const Right<Failure, List<SplitHeader>>(<SplitHeader>[]),
      );
      expect(
        await WatchSplit(repo)('s9').first,
        const Right<Failure, SplitLoad>(SplitMissing()),
      );
      verify(() => repo.watchSplit('s9')).called(1);
    },
  );

  test(
    'T13.35 · DeleteSplit meneruskan splitId & alsoDeleteTx (true dan false)',
    () async {
      final repo = _Repo();
      final snap = _FakeSnapshot();
      when(
        () => repo.deleteSplit(
          splitId: any(named: 'splitId'),
          alsoDeleteTx: any(named: 'alsoDeleteTx'),
        ),
      ).thenAnswer((_) async => Right(snap));
      final r = await DeleteSplit(repo)(
        const DeleteSplitParams(splitId: 's1', alsoDeleteTx: true),
      );
      expect(r.getOrElse(() => throw StateError('')), same(snap));
      await DeleteSplit(repo)(
        const DeleteSplitParams(splitId: 's2', alsoDeleteTx: false),
      );
      verify(
        () => repo.deleteSplit(splitId: 's1', alsoDeleteTx: true),
      ).called(1);
      verify(
        () => repo.deleteSplit(splitId: 's2', alsoDeleteTx: false),
      ).called(1);
    },
  );

  test('T13.36 · UndoDeleteSplit meneruskan snapshot yang sama', () async {
    final repo = _Repo();
    final snap = _FakeSnapshot();
    when(
      () => repo.undoDeleteSplit(snap),
    ).thenAnswer((_) async => const Right(unit));
    expect(await UndoDeleteSplit(repo)(snap), const Right<Failure, Unit>(unit));
    verify(() => repo.undoDeleteSplit(snap)).called(1);
  });

  test('T13.37 · RecordMyShare meneruskan splitId & kategori', () async {
    final repo = _Repo();
    when(
      () => repo.recordMyShare(
        splitId: any(named: 'splitId'),
        category: any(named: 'category'),
      ),
    ).thenAnswer((_) async => const Right(RecordShareOutcome.recorded));
    final r = await RecordMyShare(repo)(
      const RecordMyShareParams(splitId: 's7', category: 'transport'),
    );
    expect(
      r,
      const Right<Failure, RecordShareOutcome>(RecordShareOutcome.recorded),
    );
    verify(
      () => repo.recordMyShare(splitId: 's7', category: 'transport'),
    ).called(1);
  });

  test(
    'T13.38 · GetNameSuggestions meneruskan kunci yang dikecualikan; GetSplitDefaults meneruskan hasil',
    () async {
      final repo = _Repo();
      when(
        () => repo.getNameSuggestions(
          excludeNameKeys: any(named: 'excludeNameKeys'),
        ),
      ).thenAnswer((_) async => const Right(['Raka']));
      when(() => repo.getDefaults()).thenAnswer(
        (_) async => const Right(
          SplitDefaults(mode: SplitMode.itemized, category: 'food'),
        ),
      );
      expect(
        await GetNameSuggestions(repo)(const {'sinta'}),
        const Right<Failure, List<String>>(['Raka']),
      );
      verify(
        () => repo.getNameSuggestions(excludeNameKeys: const {'sinta'}),
      ).called(1);
      expect(
        await GetSplitDefaults(repo)(const NoParams()),
        const Right<Failure, SplitDefaults>(
          SplitDefaults(mode: SplitMode.itemized, category: 'food'),
        ),
      );
    },
  );

  test('T13.39 · kelas Params: setiap field ikut kesetaraan (Equatable)', () {
    expect(
      lengkap,
      SplitSaveParams(
        id: lengkap.id,
        title: lengkap.title,
        dayKey: lengkap.dayKey,
        draft: lengkap.draft,
        deleteRecordIfZero: true,
      ),
    );
    for (final beda in [
      SplitSaveParams(
        id: 'x',
        title: lengkap.title,
        dayKey: lengkap.dayKey,
        draft: lengkap.draft,
        deleteRecordIfZero: true,
      ),
      SplitSaveParams(
        id: lengkap.id,
        title: 'x',
        dayKey: lengkap.dayKey,
        draft: lengkap.draft,
        deleteRecordIfZero: true,
      ),
      SplitSaveParams(
        id: lengkap.id,
        title: lengkap.title,
        dayKey: 1,
        draft: lengkap.draft,
        deleteRecordIfZero: true,
      ),
      SplitSaveParams(
        id: lengkap.id,
        title: lengkap.title,
        dayKey: lengkap.dayKey,
        draft: _params.draft,
        deleteRecordIfZero: true,
      ),
      SplitSaveParams(
        id: lengkap.id,
        title: lengkap.title,
        dayKey: lengkap.dayKey,
        draft: lengkap.draft,
      ),
    ]) {
      expect(beda, isNot(lengkap));
    }
    const d = DeleteSplitParams(splitId: 'a', alsoDeleteTx: true);
    expect(d, const DeleteSplitParams(splitId: 'a', alsoDeleteTx: true));
    expect(d, isNot(const DeleteSplitParams(splitId: 'b', alsoDeleteTx: true)));
    expect(
      d,
      isNot(const DeleteSplitParams(splitId: 'a', alsoDeleteTx: false)),
    );
    const r = RecordMyShareParams(splitId: 'a', category: 'food');
    expect(r, const RecordMyShareParams(splitId: 'a', category: 'food'));
    expect(r, isNot(const RecordMyShareParams(splitId: 'b', category: 'food')));
    expect(
      r,
      isNot(const RecordMyShareParams(splitId: 'a', category: 'other')),
    );
  });
  // ── Ronde R1 (m4): pengguna yang belum menamai diri -> displayName null. ──

  test(
    'T13.52 · m4: prefs terbaca tanpa displayName -> CommitSaveSplit mengirim displayName null (bukan teks tertanam)',
    () async {
      final repo = _Repo();
      final prefs = _Prefs();
      when(
        () => prefs.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(
        () => repo.commitSave(any()),
      ).thenAnswer((_) async => const Right(SplitSaveOk()));
      await CommitSaveSplit(repo, prefs)(_params);
      final req =
          verify(() => repo.commitSave(captureAny())).captured.single
              as SplitSaveRequest;
      expect(req.displayName, isNull);
    },
  );

  test(
    'T13.53 · m4: prefs terbaca tanpa displayName -> PreviewSaveSplit mengirim displayName null',
    () async {
      final repo = _Repo();
      final prefs = _Prefs();
      when(
        () => prefs.read(),
      ).thenAnswer((_) async => PreferencesEntity.defaults);
      when(
        () => repo.previewSave(any()),
      ).thenAnswer((_) async => const Right(SplitSaveOk()));
      await PreviewSaveSplit(repo, prefs)(_params);
      final req =
          verify(() => repo.previewSave(captureAny())).captured.single
              as SplitSaveRequest;
      expect(req.displayName, isNull);
    },
  );
}
