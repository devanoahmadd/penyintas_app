import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/repositories/transaction_repository.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/delete_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_transactions_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/transaction_list_bloc.dart';

class MockGetTransactionsUseCase extends Mock
    implements GetTransactionsUseCase {}

class MockDeleteTransactionUseCase extends Mock
    implements DeleteTransactionUseCase {}

class MockTransactionRepository extends Mock implements TransactionRepository {}

class FakeGetTransactionsParams extends Fake implements GetTransactionsParams {}

void main() {
  late MockGetTransactionsUseCase mockGet;
  late MockDeleteTransactionUseCase mockDelete;
  late MockTransactionRepository mockRepo;
  late StreamController<void> perubahan;

  final tFrom = DateTime(2026, 5, 1);
  final tTo = DateTime(2026, 5, 8);

  final tTransaction = TransactionEntity(
    id: 'tx-1',
    amount: 50000,
    category: 'food',
    type: TransactionType.expense,
    date: DateTime(2026, 5, 8),
    isFixed: false,
    isSynced: true,
    createdAt: DateTime(2026, 5, 8),
    updatedAt: DateTime(2026, 5, 8),
  );

  setUpAll(() {
    registerFallbackValue(FakeGetTransactionsParams());
  });

  setUp(() {
    mockGet = MockGetTransactionsUseCase();
    mockDelete = MockDeleteTransactionUseCase();
    mockRepo = MockTransactionRepository();
    perubahan = StreamController<void>.broadcast();
    addTearDown(perubahan.close);
    when(
      () => mockRepo.watchTransactionChanges(),
    ).thenAnswer((_) => perubahan.stream);
  });

  TransactionListBloc buildBloc() => TransactionListBloc(
    getTransactions: mockGet,
    deleteTransaction: mockDelete,
    transactionRepository: mockRepo,
  );

  group('LoadTransactions', () {
    blocTest<TransactionListBloc, TransactionListState>(
      'emits Loading then Loaded with transactions',
      build: buildBloc,
      setUp: () {
        when(
          () => mockGet(any()),
        ).thenAnswer((_) async => Right([tTransaction]));
      },
      act: (bloc) => bloc.add(LoadTransactions(from: tFrom, to: tTo)),
      expect: () => [
        isA<TransactionListLoading>(),
        isA<TransactionListLoaded>()
            .having((s) => s.transactions.length, 'length', 1)
            .having((s) => s.totalSpent, 'totalSpent', 50000),
      ],
    );

    blocTest<TransactionListBloc, TransactionListState>(
      'emits Loading then Error on failure',
      build: buildBloc,
      setUp: () {
        when(
          () => mockGet(any()),
        ).thenAnswer((_) async => const Left(CacheFailure()));
      },
      act: (bloc) => bloc.add(LoadTransactions(from: tFrom, to: tTo)),
      expect: () => [
        isA<TransactionListLoading>(),
        isA<TransactionListError>(),
      ],
    );
  });

  group('FilterChanged', () {
    blocTest<TransactionListBloc, TransactionListState>(
      'filters to category when loaded',
      build: buildBloc,
      seed: () => TransactionListLoaded(
        transactions: [tTransaction],
        filtered: [tTransaction],
        totalSpent: 50000,
        typeFilter: null,
        from: tFrom,
        to: tTo,
      ),
      act: (bloc) => bloc.add(const FilterChanged(TransactionType.income)),
      expect: () => [
        isA<TransactionListLoaded>()
            .having((s) => s.filtered.length, 'filtered empty', 0)
            .having((s) => s.typeFilter, 'filter', TransactionType.income),
      ],
    );
  });

  group('DeleteTransactionRequested', () {
    blocTest<TransactionListBloc, TransactionListState>(
      'removes item from list on success',
      build: buildBloc,
      seed: () => TransactionListLoaded(
        transactions: [tTransaction],
        filtered: [tTransaction],
        totalSpent: 50000,
        typeFilter: null,
        from: tFrom,
        to: tTo,
      ),
      setUp: () {
        when(
          () => mockDelete(any()),
        ).thenAnswer((_) async => const Right(null));
      },
      act: (bloc) => bloc.add(const DeleteTransactionRequested('tx-1')),
      expect: () => [
        isA<TransactionListLoaded>()
            .having((s) => s.transactions.length, 'length', 0)
            .having((s) => s.totalSpent, 'totalSpent', 0),
      ],
    );
  });

  group('FilterSheetApplied', () {
    blocTest<TransactionListBloc, TransactionListState>(
      'filters out transactions not matching category',
      build: buildBloc,
      seed: () => TransactionListLoaded(
        transactions: [tTransaction],
        filtered: [tTransaction],
        totalSpent: 50000,
        typeFilter: null,
        from: tFrom,
        to: tTo,
      ),
      act: (bloc) =>
          bloc.add(const FilterSheetApplied(categories: {'shopping'})),
      expect: () => [
        isA<TransactionListLoaded>()
            .having((s) => s.filtered.length, 'filtered empty', 0)
            .having((s) => s.categoryFilter, 'categoryFilter set', {
              'shopping',
            }),
      ],
    );

    blocTest<TransactionListBloc, TransactionListState>(
      'null categories clears active filter and passes all transactions',
      build: buildBloc,
      seed: () => TransactionListLoaded(
        transactions: [tTransaction],
        filtered: [],
        totalSpent: 50000,
        typeFilter: null,
        categoryFilter: {'shopping'},
        from: tFrom,
        to: tTo,
      ),
      act: (bloc) => bloc.add(const FilterSheetApplied()),
      expect: () => [
        isA<TransactionListLoaded>()
            .having((s) => s.filtered.length, 'all pass', 1)
            .having((s) => s.categoryFilter, 'categoryFilter null', null),
      ],
    );

    blocTest<TransactionListBloc, TransactionListState>(
      'minAmount filters out amounts below threshold',
      build: buildBloc,
      seed: () => TransactionListLoaded(
        transactions: [tTransaction], // amount = 50000
        filtered: [tTransaction],
        totalSpent: 50000,
        typeFilter: null,
        from: tFrom,
        to: tTo,
      ),
      act: (bloc) => bloc.add(const FilterSheetApplied(minAmount: 100000)),
      expect: () => [
        isA<TransactionListLoaded>().having(
          (s) => s.filtered.length,
          'filtered empty',
          0,
        ),
      ],
    );
  });

  for (final (failure, pesan) in [
    (const SessionChangedFailure(), null),
    (const CacheFailure(), const CacheFailure().message),
  ]) {
    blocTest<TransactionListBloc, TransactionListState>(
      'gagal hapus: ${failure.runtimeType} → deleteError $pesan',
      build: buildBloc,
      seed: () => TransactionListLoaded(
        transactions: [tTransaction],
        filtered: [tTransaction],
        totalSpent: 50000,
        typeFilter: null,
        from: tFrom,
        to: tTo,
      ),
      setUp: () =>
          when(() => mockDelete(any())).thenAnswer((_) async => Left(failure)),
      act: (bloc) => bloc.add(const DeleteTransactionRequested('tx-1')),
      verify: (bloc) {
        final s = bloc.state as TransactionListLoaded;
        expect(s.deleteError, pesan);
        expect(s.transactions, [tTransaction]);
      },
    );
  }

  group('B1 · perubahan tabel transaksi', () {
    TransactionEntity tx(
      String id, {
      bool synced = false,
      bool masuk = false,
    }) => TransactionEntity(
      id: id,
      amount: 10000,
      category: 'food',
      type: masuk ? TransactionType.income : TransactionType.expense,
      date: DateTime(2026, 5, 8),
      isFixed: false,
      isSynced: synced,
      createdAt: DateTime(2026, 5, 8),
      updatedAt: DateTime(2026, 5, 8),
    );

    TransactionListLoaded dimuat(
      List<TransactionEntity> t, {
      TransactionType? tipe,
    }) => TransactionListLoaded(
      transactions: t,
      filtered: [
        for (final x in t)
          if (tipe == null || x.type == tipe) x,
      ],
      totalSpent: 0,
      typeFilter: tipe,
      from: tFrom,
      to: tTo,
    );

    blocTest<TransactionListBloc, TransactionListState>(
      'tersinkron → muat ulang senyap, filter tetap, isSynced terbaru',
      build: buildBloc,
      seed: () => dimuat([
        tx('a'),
        tx('b', masuk: true),
      ], tipe: TransactionType.expense),
      setUp: () => when(() => mockGet(any())).thenAnswer(
        (_) async => Right([tx('a', synced: true), tx('b', masuk: true)]),
      ),
      act: (_) => perubahan.add(null),
      expect: () => [
        isA<TransactionListLoaded>()
            .having((s) => s.filtered.single.isSynced, 'isSynced', isTrue)
            .having((s) => s.typeFilter, 'filter', TransactionType.expense)
            .having((s) => s.transactions.length, 'jumlah', 2),
      ],
    );

    blocTest<TransactionListBloc, TransactionListState>(
      'gagal dibaca → daftar lama tetap, tanpa layar galat',
      build: buildBloc,
      seed: () => dimuat([tx('a')]),
      setUp: () => when(
        () => mockGet(any()),
      ).thenAnswer((_) async => const Left(CacheFailure())),
      act: (_) => perubahan.add(null),
      expect: () => <TransactionListState>[],
      verify: (_) => verify(() => mockGet(any())).called(1),
    );

    test(
      'bulan diganti saat kueri berjalan → hasil bulan lama dibuang',
      () async {
        final lama = Completer<Either<Failure, List<TransactionEntity>>>();
        final jun = DateTime(2026, 6);
        when(() => mockGet(any())).thenAnswer((inv) {
          final p = inv.positionalArguments.first as GetTransactionsParams;
          if (p.from == jun) return Future.value(Right([tx('juni')]));
          return lama.future;
        });
        final bloc = buildBloc()..emit(dimuat([tx('mei')]));
        addTearDown(bloc.close);
        perubahan.add(null);
        await pumpEventQueue();
        verify(() => mockGet(any())).called(1);
        bloc.add(LoadTransactions(from: jun, to: DateTime(2026, 6, 30)));
        await pumpEventQueue();
        lama.complete(Right([tx('mei', synced: true)]));
        await pumpEventQueue();
        final s = bloc.state as TransactionListLoaded;
        expect(s.from, jun);
        expect(s.transactions.single.id, 'juni');
      },
    );

    test(
      'filter diganti saat kueri berjalan → filter baru yang dipakai',
      () async {
        final kueri = Completer<Either<Failure, List<TransactionEntity>>>();
        when(() => mockGet(any())).thenAnswer((_) => kueri.future);
        final isi = [tx('a'), tx('b', masuk: true)];
        final bloc = buildBloc()..emit(dimuat(isi));
        addTearDown(bloc.close);
        perubahan.add(null);
        await pumpEventQueue();
        bloc.add(const FilterChanged(TransactionType.income));
        await pumpEventQueue();
        kueri.complete(Right([tx('a', synced: true), tx('b', masuk: true)]));
        await pumpEventQueue();
        final s = bloc.state as TransactionListLoaded;
        expect(s.typeFilter, TransactionType.income);
        expect(s.filtered.single.id, 'b');
        expect(s.transactions.first.isSynced, isTrue);
      },
    );

    test('close → berhenti berlangganan', () async {
      final bloc = buildBloc();
      expect(perubahan.hasListener, isTrue);
      await bloc.close();
      expect(perubahan.hasListener, isFalse);
    });
  });
}
