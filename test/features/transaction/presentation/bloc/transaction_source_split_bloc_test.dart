import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/constants/split_link.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/add_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_categories_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/update_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/add_transaction_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/edit_transaction_bloc.dart';

class _Update extends Mock implements UpdateTransactionUseCase {}

class _Add extends Mock implements AddTransactionUseCase {}

class _GetCategories extends Mock implements GetCategoriesUseCase {}

class _FakeTx extends Fake implements TransactionEntity {}

final _txSplit = TransactionEntity(
  id: 'split_s1',
  amount: 34966,
  category: 'food',
  type: TransactionType.expense,
  note: 'Warung Bu Tini',
  date: DateTime(2026, 9, 24, 19, 30),
  isFixed: false,
  isSynced: false,
  createdAt: DateTime(2026, 9, 24, 19, 30),
  updatedAt: DateTime(2026, 9, 24, 19, 30),
  sourceSplitId: 's1',
);

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeTx());
    registerFallbackValue(const NoParams());
  });

  test(
    'T7.7 · EditTransactionInProgress di-seed sourceSplitId; copyWith mempertahankannya',
    () {
      final bloc = EditTransactionBloc(
        updateTransaction: _Update(),
        initial: _txSplit,
      );
      addTearDown(bloc.close);
      final s = bloc.state as EditTransactionInProgress;
      expect(s.sourceSplitId, 's1');
      expect(s.copyWith(category: 'transport', note: 'x').sourceSplitId, 's1');
    },
  );

  // Tambahan di luar daftar plan (T7.12): sabotase S12 selamat dari T7.1-T7.9.
  test(
    'T7.12 · sourceSplitId ikut props state edit: beda tautan → state tidak sama',
    () {
      final a = EditTransactionBloc(
        updateTransaction: _Update(),
        initial: _txSplit,
      );
      final b = EditTransactionBloc(
        updateTransaction: _Update(),
        initial: TransactionEntity(
          id: _txSplit.id,
          amount: _txSplit.amount,
          category: _txSplit.category,
          type: _txSplit.type,
          note: _txSplit.note,
          date: _txSplit.date,
          isFixed: _txSplit.isFixed,
          isSynced: _txSplit.isSynced,
          createdAt: _txSplit.createdAt,
          updatedAt: _txSplit.updatedAt,
        ),
      );
      addTearDown(a.close);
      addTearDown(b.close);
      expect(a.state, isNot(b.state));
    },
  );

  late _Update update;
  blocTest<EditTransactionBloc, EditTransactionState>(
    'T7.8 · edit kategori transaksi split_* → entity yang ditulis TETAP membawa sourceSplitId',
    setUp: () {
      update = _Update();
      when(() => update(any())).thenAnswer((_) async => const Right(null));
    },
    build: () =>
        EditTransactionBloc(updateTransaction: update, initial: _txSplit),
    act: (b) => b
      ..add(const EditCategorySelected('transport'))
      ..add(const SubmitEdit()),
    verify: (_) {
      final e =
          verify(() => update(captureAny())).captured.single
              as TransactionEntity;
      expect(e.sourceSplitId, 's1');
      expect(e.category, 'transport');
      expect(e.id, 'split_s1');
    },
  );

  late _Add add;
  late _GetCategories getCategories;
  blocTest<AddTransactionBloc, AddTransactionState>(
    'T7.9 · duplikat transaksi split_* lewat AddTransactionBloc → transaksi BARU tanpa tautan',
    setUp: () {
      add = _Add();
      getCategories = _GetCategories();
      when(() => add(any())).thenAnswer((_) async => const Right(null));
      when(
        () => getCategories(any()),
      ).thenAnswer((_) async => const Right(<CategoryEntity>[]));
    },
    build: () =>
        AddTransactionBloc(addTransaction: add, getCategories: getCategories),
    // Urutan event = prefill `AddTransactionSheet.initState` saat `initial != null`.
    act: (b) => b
      ..add(AmountChanged(_txSplit.amount))
      ..add(CategorySelected(_txSplit.category))
      ..add(TypeSet(_txSplit.type))
      ..add(NoteChanged(_txSplit.note!))
      ..add(const SubmitTransaction()),
    verify: (_) {
      final e =
          verify(() => add(captureAny())).captured.single as TransactionEntity;
      expect(e.sourceSplitId, isNull);
      expect(isSplitTxId(e.id), isFalse);
    },
  );
}
