import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_save_outcome.dart';
import 'package:penyintas_app/features/split/domain/usecases/commit_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/preview_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/split_save_params.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';

class _Defaults extends Mock implements GetSplitDefaults {}

class _Watch extends Mock implements WatchSplit {}

class _Prefs extends Mock implements PreferencesRepository {}

class _Preview extends Mock implements PreviewSaveSplit {}

class _Commit extends Mock implements CommitSaveSplit {}

class _Analytics extends Mock implements AnalyticsService {}

class _FakeParams extends Fake implements SplitSaveParams {}

void main() {
  late _Preview preview;
  late _Commit commit;
  late _Defaults defaults;
  late _Prefs prefs;

  setUpAll(() {
    registerFallbackValue(const NoParams());
    registerFallbackValue(_FakeParams());
  });
  setUp(() {
    preview = _Preview();
    commit = _Commit();
    defaults = _Defaults();
    prefs = _Prefs();
    when(() => defaults(any())).thenAnswer(
      (_) async =>
          const Right(SplitDefaults(mode: SplitMode.equal, category: 'food')),
    );
    when(
      () => prefs.read(),
    ).thenAnswer((_) async => PreferencesEntity.defaults);
    when(
      () => preview(any()),
    ).thenAnswer((_) async => const Right(SplitSaveOk()));
    when(
      () => commit(any()),
    ).thenAnswer((_) async => const Right(SplitSaveOk()));
  });

  /// Editor siap simpan: Rata 90.000, Aku + Raka + Sinta.
  Future<SplitEditorBloc> siap({AnalyticsService? analytics}) async {
    final b = SplitEditorBloc(
      getDefaults: defaults,
      watchSplit: _Watch(),
      preferences: prefs,
      clock: FixedClock(DateTime(2026, 9, 24, 19, 30)),
      previewSave: preview,
      commitSave: commit,
      analytics: analytics,
    )..add(const SplitEditorOpened());
    await b.stream.firstWhere((s) => s.status == SplitEditorStatus.editing);
    b
      ..add(const SplitPersonAdded('Raka'))
      ..add(const SplitPersonAdded('Sinta'))
      ..add(const SplitEqualTotalChanged(90000))
      ..add(const SplitTitleChanged('Warung'));
    await pumpEventQueue();
    return b;
  }

  SplitSaveParams paramsCommit() =>
      verify(() => commit(captureAny())).captured.last as SplitSaveParams;

  test(
    'T19.1 · preview Ok → commit → saved, dirty false; params = id/judul/tanggal/draft mode aktif',
    () async {
      final b = await siap();
      b.add(const SplitSaveRequested());
      final s = await b.stream.firstWhere(
        (s) => s.status == SplitEditorStatus.saved,
      );
      expect(s.dirty, isFalse);
      final p = paramsCommit();
      expect(
        [p.id, p.title, p.dayKey, p.deleteRecordIfZero],
        [b.state.splitId, 'Warung', 20260924, false],
      );
      expect(p.draft.equalTotal, 90000);
      expect(p.draft.items, isEmpty);
    },
  );

  test(
    'T19.2 · E8: preview NeedsConfirm → confirmDeleteRecord + nominal; TANPA commit',
    () async {
      when(
        () => preview(any()),
      ).thenAnswer((_) async => const Right(SplitSaveNeedsConfirm(30000)));
      final b = await siap();
      b.add(const SplitSaveRequested());
      final s = await b.stream.firstWhere(
        (s) => s.status == SplitEditorStatus.confirmDeleteRecord,
      );
      expect(s.confirmAmount, 30000);
      verifyNever(() => commit(any()));
    },
  );

  test(
    'T19.3 · E8: Hapus → commit dengan deleteRecordIfZero true → saved',
    () async {
      when(
        () => preview(any()),
      ).thenAnswer((_) async => const Right(SplitSaveNeedsConfirm(30000)));
      final b = await siap();
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere(
        (s) => s.status == SplitEditorStatus.confirmDeleteRecord,
      );
      b.add(const SplitDeleteRecordConfirmed());
      await b.stream.firstWhere((s) => s.status == SplitEditorStatus.saved);
      expect(paramsCommit().deleteRecordIfZero, isTrue);
    },
  );

  test('T19.4 · E8: Batal simpan → editing, tanpa commit', () async {
    when(
      () => preview(any()),
    ).thenAnswer((_) async => const Right(SplitSaveNeedsConfirm(30000)));
    final b = await siap();
    b.add(const SplitSaveRequested());
    await b.stream.firstWhere(
      (s) => s.status == SplitEditorStatus.confirmDeleteRecord,
    );
    b.add(const SplitDeleteRecordCancelled());
    await pumpEventQueue();
    expect(b.state.status, SplitEditorStatus.editing);
    expect(b.state.confirmAmount, isNull);
    verifyNever(() => commit(any()));
  });

  test(
    'T19.5 · C9: NotSignedInFailure → editing + failure terlihat; draft TETAP utuh',
    () async {
      when(
        () => commit(any()),
      ).thenAnswer((_) async => const Left(NotSignedInFailure()));
      final b = await siap();
      final sebelum = b.state.participants;
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere(
        (s) => s.status == SplitEditorStatus.editing && s.failure != null,
      );
      expect(b.state.failure, const NotSignedInFailure());
      expect(b.state.participants, sebelum);
      expect(b.state.dirty, isTrue);
    },
  );

  test(
    'T19.6 · SessionChangedFailure → editing, failure null (diam)',
    () async {
      when(
        () => commit(any()),
      ).thenAnswer((_) async => const Left(SessionChangedFailure()));
      final b = await siap();
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere((s) => s.status == SplitEditorStatus.editing);
      expect(b.state.failure, isNull);
    },
  );

  test(
    'M1 · writer menilai tak sah (preview/commit) → editing + ValidationFailure; bisa simpan lagi',
    () async {
      const tolak = Right<Failure, SplitSaveOutcome>(
        SplitSaveInvalid([SplitInvalidReason.duplicateName]),
      );
      for (final tahap in ['preview', 'commit']) {
        when(() => preview(any())).thenAnswer(
          (_) async => tahap == 'preview' ? tolak : const Right(SplitSaveOk()),
        );
        when(() => commit(any())).thenAnswer((_) async => tolak);
        final b = await siap();
        b.add(const SplitSaveRequested());
        await pumpEventQueue();
        expect(b.state.status, SplitEditorStatus.editing, reason: tahap);
        expect(b.state.failure, const ValidationFailure(), reason: tahap);

        when(
          () => preview(any()),
        ).thenAnswer((_) async => const Right(SplitSaveOk()));
        when(
          () => commit(any()),
        ).thenAnswer((_) async => const Right(SplitSaveOk()));
        b.add(const SplitSaveRequested());
        await pumpEventQueue();
        expect(b.state.status, SplitEditorStatus.saved, reason: tahap);
      }
    },
  );

  test('T19.7 · tap ganda selama saving → preview dipanggil SEKALI', () async {
    final tahan = Completer<Either<Failure, SplitSaveOutcome>>();
    when(() => preview(any())).thenAnswer((_) => tahan.future);
    final b = await siap();
    b
      ..add(const SplitSaveRequested())
      ..add(const SplitSaveRequested());
    await pumpEventQueue();
    tahan.complete(const Right(SplitSaveOk()));
    await b.stream.firstWhere((s) => s.status == SplitEditorStatus.saved);
    verify(() => preview(any())).called(1);
  });

  test('T19.8 · draft tak sah → tak ada panggilan simpan', () async {
    final b = await siap();
    b
      ..add(const SplitEqualTotalChanged(1))
      ..add(const SplitSaveRequested());
    await pumpEventQueue();
    verifyNever(() => preview(any()));
  });

  test(
    'T19.9 · galat lain (CacheFailure) → editing + failure terlihat',
    () async {
      when(
        () => preview(any()),
      ).thenAnswer((_) async => const Left(CacheFailure()));
      final b = await siap();
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere((s) => s.failure != null);
      expect(b.state.status, SplitEditorStatus.editing);
    },
  );

  test(
    'T19.10 · V10: event ubah-draft selama saving DIABAIKAN — yang disimpan = yang terlihat saat tombol ditekan',
    () async {
      final tahan = Completer<Either<Failure, SplitSaveOutcome>>();
      when(() => preview(any())).thenAnswer((_) => tahan.future);
      final b = await siap();
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere((s) => s.status == SplitEditorStatus.saving);
      b
        ..add(const SplitPersonAdded('Bima'))
        ..add(const SplitEqualTotalChanged(120000));
      await pumpEventQueue();
      expect(b.state.participants.map((p) => p.name), isNot(contains('Bima')));
      expect(b.state.equalTotal, 90000);
      tahan.complete(const Right(SplitSaveOk()));
      await b.stream.firstWhere((s) => s.status == SplitEditorStatus.saved);
      expect(paramsCommit().draft.equalTotal, 90000);
    },
  );

  void stubSimpan(_Analytics an) => when(
    () => an.logSplitSaved(
      mode: any(named: 'mode'),
      participantCount: any(named: 'participantCount'),
      itemCountBucket: any(named: 'itemCountBucket'),
      isEdit: any(named: 'isEdit'),
    ),
  ).thenAnswer((_) async {});

  test(
    'T31.5 · commit Ok → logSplitSaved SEKALI (mode wire, peserta, bucket, isEdit); NeedsConfirm/galat → tidak',
    () async {
      final an = _Analytics();
      stubSimpan(an);
      var b = await siap(
        analytics: an,
      ); // Rata 90.000 · Aku + Raka + Sinta · split baru
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere((s) => s.status == SplitEditorStatus.saved);
      verify(
        () => an.logSplitSaved(
          mode: 'equal',
          participantCount: 3,
          itemCountBucket: '0',
          isEdit: false,
        ),
      ).called(1);
      clearInteractions(an); // jalur berikutnya: tak boleh ada panggilan baru

      when(
        () => preview(any()),
      ).thenAnswer((_) async => const Right(SplitSaveNeedsConfirm(30000)));
      b = await siap(analytics: an);
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere(
        (s) => s.status == SplitEditorStatus.confirmDeleteRecord,
      );

      when(
        () => preview(any()),
      ).thenAnswer((_) async => const Right(SplitSaveOk()));
      when(
        () => commit(any()),
      ).thenAnswer((_) async => const Left(CacheFailure()));
      b = await siap(analytics: an);
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere((s) => s.failure != null);

      verifyNever(
        () => an.logSplitSaved(
          mode: any(named: 'mode'),
          participantCount: any(named: 'participantCount'),
          itemCountBucket: any(named: 'itemCountBucket'),
          isEdit: any(named: 'isEdit'),
        ),
      );
    },
  );

  test(
    'T31.9 · konfirmasi hapus catatan → commit Ok → logSplitSaved SEKALI',
    () async {
      final an = _Analytics();
      stubSimpan(an);
      when(
        () => preview(any()),
      ).thenAnswer((_) async => const Right(SplitSaveNeedsConfirm(30000)));
      final b = await siap(analytics: an);
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere(
        (s) => s.status == SplitEditorStatus.confirmDeleteRecord,
      );
      b.add(const SplitDeleteRecordConfirmed());
      await b.stream.firstWhere((s) => s.status == SplitEditorStatus.saved);
      verify(
        () => an.logSplitSaved(
          mode: 'equal',
          participantCount: 3,
          itemCountBucket: '0',
          isEdit: false,
        ),
      ).called(1);
    },
  );

  test(
    'T31.10 · logSplitSaved melempar Future galat → simpan tetap saved, galat tak lolos ke zona',
    () async {
      final an = _Analytics();
      when(
        () => an.logSplitSaved(
          mode: any(named: 'mode'),
          participantCount: any(named: 'participantCount'),
          itemCountBucket: any(named: 'itemCountBucket'),
          isEdit: any(named: 'isEdit'),
        ),
      ).thenAnswer((_) => Future.error(StateError('analytics')));
      final galat = <Object>[];
      await runZonedGuarded(() async {
        final b = await siap(analytics: an);
        b.add(const SplitSaveRequested());
        final s = await b.stream.firstWhere(
          (s) => s.status == SplitEditorStatus.saved,
        );
        expect(s.failure, isNull);
        await pumpEventQueue();
      }, (e, _) => galat.add(e));
      expect(galat, isEmpty);
      verify(
        () => an.logSplitSaved(
          mode: 'equal',
          participantCount: 3,
          itemCountBucket: '0',
          isEdit: false,
        ),
      ).called(1);
    },
  );

  test(
    'T31.11 · privasi: argumen telemetri simpan tak memuat judul, nama, atau nominal fixture',
    () async {
      final an = _Analytics();
      stubSimpan(an);
      final b = await siap(analytics: an);
      b.add(const SplitSaveRequested());
      await b.stream.firstWhere((s) => s.status == SplitEditorStatus.saved);
      final panggilan = verify(
        () => an.logSplitSaved(
          mode: captureAny(named: 'mode'),
          participantCount: captureAny(named: 'participantCount'),
          itemCountBucket: captureAny(named: 'itemCountBucket'),
          isEdit: captureAny(named: 'isEdit'),
        ),
      ).captured;
      for (final v in panggilan) {
        expect(
          v.toString(),
          isNot(
            anyOf(
              contains('Warung'),
              contains('Raka'),
              contains('Sinta'),
              contains('90000'),
            ),
          ),
        );
      }
    },
  );
}
