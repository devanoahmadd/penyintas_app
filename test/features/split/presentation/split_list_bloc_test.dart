import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';
import 'package:penyintas_app/features/split/domain/usecases/restore_splits.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_monthly_summary.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_splits.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';

class _Watch extends Mock implements WatchSplits {}

class _Ringkasan extends Mock implements WatchMonthlySummaries {}

class _Pulihkan extends Mock implements RestoreSplits {}

_Pulihkan _pulih([Either<Failure, bool> hasil = const Right(true)]) {
  final p = _Pulihkan();
  when(() => p(any())).thenAnswer((_) async => hasil);
  return p;
}

_Ringkasan _kosong() {
  final r = _Ringkasan();
  when(
    () => r(any()),
  ).thenAnswer((_) => Stream.value(const Right(<SplitMonthlySummary>[])));
  return r;
}

SplitHeader header(String id, int dayKey, {bool recorded = false}) =>
    SplitHeader(
      id: id,
      title: '',
      dayKey: dayKey,
      mode: SplitMode.equal,
      total: 90000,
      myShare: 30000,
      paidByMe: true,
      payloadState: SplitPayloadState.ok,
      isRecorded: recorded,
      createdAt: DateTime(2026, 9, 24),
      updatedAt: DateTime(2026, 9, 24),
    );

/// Pemulihan yang tak pernah selesai: test stream daftar tak kebagian emisinya.
_Pulihkan _tertahan() {
  final p = _Pulihkan();
  when(
    () => p(any()),
  ).thenAnswer((_) => Completer<Either<Failure, bool>>().future);
  return p;
}

void main() {
  setUpAll(() => registerFallbackValue(const NoParams()));

  test(
    'T17.1 · groupSplitsByMonth: per bulan dayKey, urutan input dipertahankan',
    () {
      final g = groupSplitsByMonth([
        header('a', 20261002),
        header('b', 20260930),
        header('c', 20260901),
      ]);
      expect(g.map((m) => m.monthKey), [202610, 202609]);
      expect(g.last.items.map((h) => h.id), ['b', 'c']);
    },
  );

  late _Watch watch;
  blocTest<SplitListBloc, SplitListState>(
    'T17.2 · Started → loaded berkelompok; galat SETELAH data → tetap loaded + failure (V12, data tak hilang)',
    setUp: () {
      watch = _Watch();
      when(() => watch(any())).thenAnswer(
        (_) => Stream.fromIterable([
          Right([header('a', 20260924)]),
          const Left(CacheFailure()),
        ]),
      );
    },
    build: () => SplitListBloc(
      watchSplits: watch,
      watchSummaries: _kosong(),
      restoreSplits: _tertahan(),
    ),
    act: (b) => b.add(const SplitListStarted()),
    expect: () => [
      isA<SplitListState>()
          .having((s) => s.status, 'status', SplitListStatus.loaded)
          .having((s) => s.months.single.items.single.id, 'id', 'a'),
      isA<SplitListState>()
          .having((s) => s.status, 'status', SplitListStatus.loaded)
          .having((s) => s.failure, 'failure', const CacheFailure())
          .having((s) => s.months.single.items.single.id, 'id', 'a'),
    ],
  );

  blocTest<SplitListBloc, SplitListState>(
    'T17.10 · V12: galat SEBELUM ada data → failure',
    setUp: () {
      watch = _Watch();
      when(
        () => watch(any()),
      ).thenAnswer((_) => Stream.value(const Left(CacheFailure())));
    },
    build: () => SplitListBloc(
      watchSplits: watch,
      watchSummaries: _kosong(),
      restoreSplits: _tertahan(),
    ),
    act: (b) => b.add(const SplitListStarted()),
    expect: () => [
      isA<SplitListState>().having(
        (s) => s.status,
        'status',
        SplitListStatus.failure,
      ),
    ],
  );

  const sept = SplitMonthlySummary(
    monthKey: 202609,
    count: 1,
    myShareSum: 30000,
    coveredSum: 60000,
    unrecordedSum: 30000,
  );

  test(
    'T30.4 · state.summaries dipetakan per monthKey dari stream ringkasan',
    () async {
      final w = _Watch();
      final r = _Ringkasan();
      when(
        () => w(any()),
      ).thenAnswer((_) => Stream.value(Right([header('a', 20260924)])));
      when(() => r(any())).thenAnswer((_) => Stream.value(const Right([sept])));
      final b = SplitListBloc(
        watchSplits: w,
        watchSummaries: r,
        restoreSplits: _pulih(),
      )..add(const SplitListStarted());
      addTearDown(b.close);
      final s = await b.stream.firstWhere((s) => s.summaries.isNotEmpty);
      expect(s.summaries, {202609: sept});
    },
  );

  test(
    'T30.9 · galat ringkasan tak menjatuhkan Riwayat: tetap loaded, failure null, daftar tampil',
    () async {
      final w = _Watch();
      final r = _Ringkasan();
      when(
        () => w(any()),
      ).thenAnswer((_) => Stream.value(Right([header('a', 20260924)])));
      when(
        () => r(any()),
      ).thenAnswer((_) => Stream.value(const Left(CacheFailure())));
      final b = SplitListBloc(
        watchSplits: w,
        watchSummaries: r,
        restoreSplits: _pulih(),
      )..add(const SplitListStarted());
      addTearDown(b.close);
      final s = await b.stream.firstWhere(
        (s) => s.status == SplitListStatus.loaded,
      );
      await pumpEventQueue();
      expect(b.state.status, SplitListStatus.loaded);
      expect(b.state.failure, isNull);
      expect(b.state.months.single.items.single.id, 'a');
      expect(s.summaries, isEmpty);
    },
  );

  test(
    'T30.9b · ringkasan tiba lebih dulu tak mengubah status menjadi loaded',
    () async {
      final w = _Watch();
      final r = _Ringkasan();
      when(() => w(any())).thenAnswer((_) => const Stream.empty());
      when(() => r(any())).thenAnswer((_) => Stream.value(const Right([sept])));
      final b = SplitListBloc(
        watchSplits: w,
        watchSummaries: r,
        restoreSplits: _pulih(),
      )..add(const SplitListStarted());
      addTearDown(b.close);
      await b.stream.firstWhere((s) => s.summaries.isNotEmpty);
      expect(b.state.status, SplitListStatus.loading);
    },
  );

  group('#315 — keadaan pemulihan dari cloud', () {
    _Watch kosong() {
      final w = _Watch();
      when(
        () => w(any()),
      ).thenAnswer((_) => Stream.value(const Right(<SplitHeader>[])));
      return w;
    }

    SplitListBloc bloc(RestoreSplits p, {Duration? batas}) => SplitListBloc(
      watchSplits: kosong(),
      watchSummaries: _kosong(),
      restoreSplits: p,
      restoreTimeout: batas ?? const Duration(seconds: 15),
    );

    test('B0 · keadaan awal memuat: jangan klaim "kosong" sebelum pasti', () {
      expect(bloc(_pulih()).state.restore, SplitRestoreStatus.memuat);
    });

    test('B1 · Started memulihkan sekali → selesai', () async {
      final p = _pulih();
      final b = bloc(p)..add(const SplitListStarted());
      await pumpEventQueue();
      expect(b.state.restore, SplitRestoreStatus.selesai);
      verify(() => p(any())).called(1);
      await b.close();
    });

    test('B2 · belum tuntas → gagal; "Coba lagi" → memuat → selesai', () async {
      final p = _pulih(const Right(false));
      final b = bloc(p)..add(const SplitListStarted());
      await pumpEventQueue();
      expect(b.state.restore, SplitRestoreStatus.gagal);

      when(() => p(any())).thenAnswer((_) async => const Right(true));
      final jejak = <SplitRestoreStatus>[];
      final sub = b.stream.listen((s) => jejak.add(s.restore));
      b.add(const SplitRestoreRequested());
      await pumpEventQueue();
      expect(jejak, [SplitRestoreStatus.memuat, SplitRestoreStatus.selesai]);
      await sub.cancel();
      await b.close();
    });

    test('B3 · Left → gagal', () async {
      final b = bloc(_pulih(const Left(ServerFailure())))
        ..add(const SplitListStarted());
      await pumpEventQueue();
      expect(b.state.restore, SplitRestoreStatus.gagal);
      await b.close();
    });

    test(
      'B4 · menggantung lewat batas tampil → gagal (bukan spinner abadi)',
      () async {
        final p = _Pulihkan();
        when(
          () => p(any()),
        ).thenAnswer((_) => Completer<Either<Failure, bool>>().future);
        final b = bloc(p, batas: const Duration(milliseconds: 10))
          ..add(const SplitListStarted());
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(b.state.restore, SplitRestoreStatus.gagal);
        await b.close();
      },
    );

    test(
      'B5 · ketuk "Coba lagi" berulang selagi berjalan → satu tarikan',
      () async {
        final gerbang = Completer<Either<Failure, bool>>();
        final p = _Pulihkan();
        when(() => p(any())).thenAnswer((_) => gerbang.future);
        final b = bloc(p)..add(const SplitListStarted());
        await pumpEventQueue();
        b
          ..add(const SplitRestoreRequested())
          ..add(const SplitRestoreRequested());
        await pumpEventQueue();
        verify(() => p(any())).called(1);
        gerbang.complete(const Right(true));
        await pumpEventQueue();
        await b.close();
      },
    );
  });
}
