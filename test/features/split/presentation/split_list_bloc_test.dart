import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_splits.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';

class _Watch extends Mock implements WatchSplits {}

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
    build: () => SplitListBloc(watchSplits: watch),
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
    build: () => SplitListBloc(watchSplits: watch),
    act: (b) => b.add(const SplitListStarted()),
    expect: () => [
      isA<SplitListState>().having(
        (s) => s.status,
        'status',
        SplitListStatus.failure,
      ),
    ],
  );
}
