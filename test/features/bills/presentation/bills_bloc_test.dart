import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_scheduler.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_settings_datasource.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/bills/domain/usecases/create_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/delete_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/pay_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/update_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/bills/domain/usecases/watch_active_bills_usecase.dart';
import 'package:penyintas_app/features/bills/presentation/bloc/bills_bloc.dart';
import 'package:penyintas_app/features/budget/domain/entities/budget_settings_entity.dart';
import 'package:penyintas_app/features/budget/domain/repositories/budget_repository.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/fixed_expense_gate.dart';

// ── Mocks ────────────────────────────────────────────────────────────────────

class MockWatchActiveBillsUseCase extends Mock
    implements WatchActiveBillsUseCase {}

class MockCreateBillUseCase extends Mock implements CreateBillUseCase {}

class MockUpdateBillUseCase extends Mock implements UpdateBillUseCase {}

class MockDeleteBillUseCase extends Mock implements DeleteBillUseCase {}

class MockBillRepository extends Mock implements BillRepository {}

class MockPayBillUseCase extends Mock implements PayBillUseCase {}

class MockBillReminderScheduler extends Mock implements BillReminderScheduler {}

class MockBillReminderSettingsDatasource extends Mock
    implements BillReminderSettingsDatasource {}

class MockBudgetRepository extends Mock implements BudgetRepository {}

class FakeBillModel extends Fake implements BillModel {}

class FakeTransactionEntity extends Fake implements TransactionEntity {}

// ── Helpers ──────────────────────────────────────────────────────────────────

BillEntity _makeBill({
  int id = 1,
  String? cloudId,
  String name = 'Kos Bu Tini',
  int estimatedAmount = 750000,
  String category = 'housing',
  bool isFixedNeed = true,
  String? notes,
  DateTime? dueDate,
  Recurrence recurrence = Recurrence.monthly,
  int? installmentTotal,
  int installmentsPaid = 0,
  DateTime? recurrenceEndDate,
  int? dueDayOfMonth = 5,
  int? reminderDaysBefore = 3,
  bool reminderEnabled = true,
  BillStatus status = BillStatus.active,
  DateTime? createdAt,
  DateTime? updatedAt,
}) => BillEntity(
  id: id,
  cloudId: cloudId,
  name: name,
  estimatedAmount: estimatedAmount,
  category: category,
  isFixedNeed: isFixedNeed,
  notes: notes,
  dueDate: dueDate ?? DateTime(2026, 8, 5),
  recurrence: recurrence,
  installmentTotal: installmentTotal,
  installmentsPaid: installmentsPaid,
  recurrenceEndDate: recurrenceEndDate,
  dueDayOfMonth: dueDayOfMonth,
  reminderDaysBefore: reminderDaysBefore,
  reminderEnabled: reminderEnabled,
  status: status,
  createdAt: createdAt ?? DateTime(2026, 7, 1),
  updatedAt: updatedAt ?? DateTime(2026, 7, 1),
);

final _seen = BillProgress.of(_makeBill());

/// Tagihan id 7 yang dibayar di berkas ini, dan keadaannya sesudah bayar.
final _bill = _makeBill(
  id: 7,
  dueDayOfMonth: 25,
  dueDate: DateTime(2026, 7, 25),
);
final _sebelum = BillProgress.of(_bill);
final _sesudah = BillProgress(
  dueDate: DateTime(2026, 8, 25),
  installmentsPaid: 1,
  status: BillStatus.active,
);

UndoSnapshot _snapshotUndo({String? txId}) =>
    UndoSnapshot(billId: 7, before: _sebelum, after: _sesudah, txId: txId);

BillMarkedPaid _bayar({bool includeAsFixed = true, bool optOut = false}) =>
    BillMarkedPaid(
      billId: 7,
      seen: _sebelum,
      actualAmount: 800000,
      paidDate: DateTime(2026, 7, 26),
      includeAsFixed: includeAsFixed,
      optOutTransaction: optOut,
    );

BillModel _makeBillModel({
  String? cloudId,
  String name = 'Kos Bu Tini',
  int estimatedAmount = 750000,
  String category = 'housing',
  bool isFixedNeed = true,
  String? notes,
  DateTime? dueDate,
  Recurrence recurrence = Recurrence.monthly,
  int? installmentTotal,
  int installmentsPaid = 0,
  DateTime? recurrenceEndDate,
  int? dueDayOfMonth = 5,
  int? reminderDaysBefore = 3,
  bool reminderEnabled = true,
  BillStatus status = BillStatus.active,
  DateTime? createdAt,
  DateTime? updatedAt,
}) => BillModel(
  cloudId: cloudId,
  name: name,
  estimatedAmount: estimatedAmount,
  category: category,
  isFixedNeed: isFixedNeed,
  notes: notes,
  dueDate: dueDate ?? DateTime(2026, 8, 5),
  recurrence: recurrence,
  installmentTotal: installmentTotal,
  installmentsPaid: installmentsPaid,
  recurrenceEndDate: recurrenceEndDate,
  dueDayOfMonth: dueDayOfMonth,
  reminderDaysBefore: reminderDaysBefore,
  reminderEnabled: reminderEnabled,
  status: status,
  createdAt: createdAt ?? DateTime(2026, 7, 1),
  updatedAt: updatedAt ?? DateTime(2026, 7, 1),
);

void main() {
  late MockWatchActiveBillsUseCase mockWatchActiveBills;
  late MockCreateBillUseCase mockCreateBill;
  late MockUpdateBillUseCase mockUpdateBill;
  late MockDeleteBillUseCase mockDeleteBill;
  late MockBillRepository mockBillRepository;
  late MockPayBillUseCase mockPayBill;
  late MockBillReminderScheduler mockScheduler;
  late MockBillReminderSettingsDatasource mockReminderSettings;

  setUpAll(() {
    registerFallbackValue(const NoParams());
    registerFallbackValue(FakeBillModel());
    registerFallbackValue(_seen);
    registerFallbackValue(FakeTransactionEntity());
    registerFallbackValue(BillStatus.active);
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(<BillEntity>[]);
  });

  setUp(() {
    mockWatchActiveBills = MockWatchActiveBillsUseCase();
    mockCreateBill = MockCreateBillUseCase();
    mockUpdateBill = MockUpdateBillUseCase();
    mockDeleteBill = MockDeleteBillUseCase();
    mockBillRepository = MockBillRepository();
    mockPayBill = MockPayBillUseCase();
    mockScheduler = MockBillReminderScheduler();
    mockReminderSettings = MockBillReminderSettingsDatasource();

    // Default: stream aktif kosong (dipakai `_reschedule` internal BillsBloc
    // utk ambil snapshot bill aktif TERKINI pasca mutasi) + setting default
    // (1, 9). Test grup 'Reschedule pengingat' meng-override sesuai kasus.
    when(
      () => mockWatchActiveBills(any()),
    ).thenAnswer((_) => Stream.value(const Right(<BillEntity>[])));
    when(
      () => mockReminderSettings.read(),
    ).thenAnswer((_) async => (daysBefore: 1, hour: 9));
    when(
      () => mockScheduler.rescheduleAll(
        any(),
        globalDaysBefore: any(named: 'globalDaysBefore'),
        globalHour: any(named: 'globalHour'),
      ),
    ).thenAnswer((_) async {});
    when(() => mockScheduler.cancelFor(any())).thenAnswer((_) async {});
  });

  BillsBloc buildBloc() => BillsBloc(
    watchActiveBills: mockWatchActiveBills,
    createBill: mockCreateBill,
    updateBill: mockUpdateBill,
    deleteBill: mockDeleteBill,
    billRepository: mockBillRepository,
    payBill: mockPayBill,
    reminderScheduler: mockScheduler,
    reminderSettings: mockReminderSettings,
  );

  void stubBayar({BillEntity? bill, Either<Failure, BillProgress>? hasil}) {
    when(
      () => mockBillRepository.getBillById(any()),
    ).thenAnswer((_) async => Right(bill ?? _bill));
    when(
      () => mockPayBill(
        billId: any(named: 'billId'),
        seen: any(named: 'seen'),
        transaction: any(named: 'transaction'),
      ),
    ).thenAnswer((_) async => hasil ?? Right(_sesudah));
  }

  TransactionEntity? transaksiTerkirim() =>
      verify(
            () => mockPayBill(
              billId: 7,
              seen: _sebelum,
              transaction: captureAny(named: 'transaction'),
            ),
          ).captured.single
          as TransactionEntity?;

  void stubUrungkan(Either<Failure, void> hasil) => when(
    () => mockBillRepository.undoBillPayment(
      billId: any(named: 'billId'),
      expected: any(named: 'expected'),
      restoreTo: any(named: 'restoreTo'),
      txId: any(named: 'txId'),
    ),
  ).thenAnswer((_) async => hasil);

  void verifyReschedule(int kali) {
    dynamic panggil() => mockScheduler.rescheduleAll(
      any(),
      globalDaysBefore: any(named: 'globalDaysBefore'),
      globalHour: any(named: 'globalHour'),
    );
    kali == 0 ? verifyNever(panggil) : verify(panggil).called(kali);
  }

  group('BillsSubscribed', () {
    final tEntity = _makeBill();

    blocTest<BillsBloc, BillsState>(
      'emits [loading, success] dengan bills terisi saat stream berhasil',
      build: buildBloc,
      setUp: () {
        when(() => mockWatchActiveBills(any())).thenAnswer(
          (_) => Stream.value(Right<Failure, List<BillEntity>>([tEntity])),
        );
      },
      act: (bloc) => bloc.add(const BillsSubscribed()),
      expect: () => [
        isA<BillsState>().having(
          (s) => s.status,
          'status',
          BillsStatus.loading,
        ),
        isA<BillsState>()
            .having((s) => s.status, 'status', BillsStatus.success)
            .having((s) => s.bills, 'bills', [tEntity]),
      ],
    );

    blocTest<BillsBloc, BillsState>(
      'emits [loading, failure] saat stream gagal',
      build: buildBloc,
      setUp: () {
        when(() => mockWatchActiveBills(any())).thenAnswer(
          (_) =>
              Stream.value(const Left(CacheFailure('Gagal memuat tagihan.'))),
        );
      },
      act: (bloc) => bloc.add(const BillsSubscribed()),
      expect: () => [
        isA<BillsState>().having(
          (s) => s.status,
          'status',
          BillsStatus.loading,
        ),
        isA<BillsState>().having(
          (s) => s.status,
          'status',
          BillsStatus.failure,
        ),
      ],
    );
  });

  group('BillAdded', () {
    blocTest<BillsBloc, BillsState>(
      'memanggil createBill usecase',
      build: buildBloc,
      setUp: () {
        when(
          () => mockCreateBill(any()),
        ).thenAnswer((_) async => const Right(1));
      },
      act: (bloc) => bloc.add(BillAdded(_makeBillModel())),
      verify: (_) {
        verify(() => mockCreateBill(any())).called(1);
      },
    );
  });

  group('BillUpdated', () {
    blocTest<BillsBloc, BillsState>(
      'memanggil updateBill usecase',
      build: buildBloc,
      setUp: () {
        when(
          () => mockUpdateBill(
            id: any(named: 'id'),
            seen: any(named: 'seen'),
            model: any(named: 'model'),
          ),
        ).thenAnswer((_) async => const Right(null));
      },
      act: (bloc) =>
          bloc.add(BillUpdated(id: 7, seen: _seen, model: _makeBillModel())),
      verify: (_) {
        verify(
          () => mockUpdateBill(
            id: 7,
            seen: _seen,
            model: any(named: 'model'),
          ),
        ).called(1);
      },
    );
  });

  group('BillDeleted', () {
    blocTest<BillsBloc, BillsState>(
      'memanggil deleteBill usecase',
      build: buildBloc,
      setUp: () {
        when(
          () => mockDeleteBill(any()),
        ).thenAnswer((_) async => const Right(null));
      },
      act: (bloc) => bloc.add(const BillDeleted(5)),
      verify: (_) {
        verify(() => mockDeleteBill(5)).called(1);
      },
    );
  });

  group('BillMarkedPaid', () {
    blocTest<BillsBloc, BillsState>(
      'mengirim seen dan transaksi yang benar (category/type/amount/isFixed/'
      'sourceBillId)',
      build: buildBloc,
      // `category: internet` + isFixed: keduanya independen (§4.2).
      setUp: () => stubBayar(bill: _bill.copyWith(category: 'internet')),
      act: (bloc) => bloc.add(_bayar()),
      verify: (_) {
        final t = transaksiTerkirim()!;
        expect(
          [t.amount, t.category, t.type, t.isFixed, t.sourceBillId, t.date],
          [
            800000,
            'internet',
            TransactionType.expense,
            true,
            7,
            DateTime(2026, 7, 26),
          ],
        );
        expect(t.id, isNotEmpty);
      },
    );

    blocTest<BillsBloc, BillsState>(
      'opt-out → tanpa transaksi, tagihan tetap dibayar, txId undo null',
      build: buildBloc,
      setUp: stubBayar,
      act: (bloc) => bloc.add(_bayar(optOut: true)),
      expect: () => [
        isA<BillsState>().having(
          (s) => s.lastUndo,
          'lastUndo',
          _snapshotUndo(),
        ),
      ],
      verify: (_) => expect(transaksiTerkirim(), isNull),
    );

    blocTest<BillsBloc, BillsState>(
      'sukses → lastUndo memuat keadaan sebelum, sesudah, dan id transaksinya',
      build: buildBloc,
      setUp: stubBayar,
      act: (bloc) => bloc.add(_bayar()),
      verify: (bloc) {
        expect(bloc.state.status, BillsStatus.success);
        expect(
          bloc.state.lastUndo,
          _snapshotUndo(txId: transaksiTerkirim()!.id),
        );
      },
    );

    // Semua emisi diperiksa: emisi sukses menghapus actionFailure, jadi state
    // akhir saja tidak cukup.
    test('dua BillMarkedPaid beruntun → satu lastUndo dan satu '
        'BillChangedFailure', () async {
      stubBayar();
      var n = 0;
      when(
        () => mockPayBill(
          billId: any(named: 'billId'),
          seen: any(named: 'seen'),
          transaction: any(named: 'transaction'),
        ),
      ).thenAnswer(
        (_) async =>
            n++ == 0 ? Right(_sesudah) : const Left(BillChangedFailure()),
      );
      final bloc = buildBloc();
      final emisi = <BillsState>[];
      final sub = bloc.stream.listen(emisi.add);
      bloc
        ..add(_bayar())
        ..add(_bayar());
      await pumpEventQueue();
      await sub.cancel();
      await bloc.close();
      expect(emisi.map((s) => s.lastUndo).nonNulls.toSet(), hasLength(1));
      expect(
        emisi.map((s) => s.actionFailure).nonNulls.toSet().single.failure,
        isA<BillChangedFailure>(),
      );
    });

    blocTest<BillsBloc, BillsState>(
      'gagal bayar → pengingat tidak dijadwalkan ulang',
      build: buildBloc,
      setUp: () => stubBayar(hasil: const Left(CacheFailure('boom'))),
      act: (bloc) => bloc.add(_bayar()),
      verify: (_) {
        verifyReschedule(0);
        verifyNever(() => mockScheduler.cancelFor(any()));
      },
    );
  });

  group('BillPaymentUndone', () {
    blocTest<BillsBloc, BillsState>(
      'mengirim keadaan yang diharapkan, yang dipulihkan, dan txId; lalu '
      'lastUndo dihapus dan pengingat diatur ulang',
      build: buildBloc,
      seed: () => BillsState(
        status: BillsStatus.success,
        lastUndo: _snapshotUndo(txId: 'tx-1'),
      ),
      setUp: () => stubUrungkan(const Right(null)),
      act: (bloc) => bloc.add(BillPaymentUndone(_snapshotUndo(txId: 'tx-1'))),
      expect: () => [
        isA<BillsState>()
            .having((s) => s.status, 'status', BillsStatus.success)
            .having((s) => s.lastUndo, 'lastUndo', isNull),
      ],
      verify: (_) {
        verify(
          () => mockBillRepository.undoBillPayment(
            billId: 7,
            expected: _sesudah,
            restoreTo: _sebelum,
            txId: 'tx-1',
          ),
        ).called(1);
        verifyReschedule(1);
        verifyNever(() => mockScheduler.cancelFor(any()));
      },
    );

    for (final (nama, failure, tetap) in [
      (
        'BillChangedFailure → lastUndo dihapus',
        const BillChangedFailure(),
        false,
      ),
      ('CacheFailure → lastUndo tetap', const CacheFailure('x'), true),
    ]) {
      blocTest<BillsBloc, BillsState>(
        'ditolak: $nama, pengingat tidak disentuh',
        build: buildBloc,
        seed: () => BillsState(
          status: BillsStatus.success,
          lastUndo: _snapshotUndo(txId: 'tx-1'),
        ),
        setUp: () => stubUrungkan(Left(failure)),
        act: (bloc) => bloc.add(BillPaymentUndone(_snapshotUndo(txId: 'tx-1'))),
        verify: (bloc) {
          expect(bloc.state.actionFailure?.aksi, BillWriteAction.undoPayment);
          expect(bloc.state.actionFailure?.failure, failure);
          expect(bloc.state.lastUndo, tetap ? isNotNull : isNull);
          verifyReschedule(0);
        },
      );
    }
  });

  group('Reschedule pengingat (Task 6.2)', () {
    blocTest<BillsBloc, BillsState>(
      'BillAdded sukses → rescheduleAll dipanggil dgn setting terkini (1, 9)',
      build: buildBloc,
      setUp: () {
        when(
          () => mockCreateBill(any()),
        ).thenAnswer((_) async => const Right(1));
      },
      act: (bloc) => bloc.add(BillAdded(_makeBillModel())),
      verify: (_) {
        verify(
          () => mockScheduler.rescheduleAll(
            any(),
            globalDaysBefore: 1,
            globalHour: 9,
          ),
        ).called(1);
      },
    );

    blocTest<BillsBloc, BillsState>(
      'BillAdded gagal → rescheduleAll TIDAK dipanggil',
      build: buildBloc,
      setUp: () {
        when(
          () => mockCreateBill(any()),
        ).thenAnswer((_) async => const Left(CacheFailure('boom')));
      },
      act: (bloc) => bloc.add(BillAdded(_makeBillModel())),
      verify: (_) {
        verifyNever(
          () => mockScheduler.rescheduleAll(
            any(),
            globalDaysBefore: any(named: 'globalDaysBefore'),
            globalHour: any(named: 'globalHour'),
          ),
        );
      },
    );

    blocTest<BillsBloc, BillsState>(
      'BillUpdated sukses → rescheduleAll dipanggil',
      build: buildBloc,
      setUp: () {
        when(
          () => mockUpdateBill(
            id: any(named: 'id'),
            seen: any(named: 'seen'),
            model: any(named: 'model'),
          ),
        ).thenAnswer((_) async => const Right(null));
      },
      act: (bloc) =>
          bloc.add(BillUpdated(id: 7, seen: _seen, model: _makeBillModel())),
      verify: (_) {
        verify(
          () => mockScheduler.rescheduleAll(
            any(),
            globalDaysBefore: any(named: 'globalDaysBefore'),
            globalHour: any(named: 'globalHour'),
          ),
        ).called(1);
      },
    );

    blocTest<BillsBloc, BillsState>(
      '(c) BillDeleted sukses → cancelFor(id) EKSPLISIT (F3, notif tak yatim)',
      build: buildBloc,
      setUp: () {
        when(
          () => mockDeleteBill(any()),
        ).thenAnswer((_) async => const Right(null));
      },
      act: (bloc) => bloc.add(const BillDeleted(5)),
      verify: (_) {
        verify(() => mockScheduler.cancelFor(5)).called(1);
      },
    );

    blocTest<BillsBloc, BillsState>(
      'BillDeleted gagal → cancelFor TIDAK dipanggil',
      build: buildBloc,
      setUp: () {
        when(
          () => mockDeleteBill(any()),
        ).thenAnswer((_) async => const Left(CacheFailure('boom')));
      },
      act: (bloc) => bloc.add(const BillDeleted(5)),
      verify: (_) {
        verifyNever(() => mockScheduler.cancelFor(any()));
      },
    );

    blocTest<BillsBloc, BillsState>(
      '(d) BillMarkedPaid → completed (tenor habis) → cancelFor(billId) '
      'EKSPLISIT (F3, simetris dgn delete)',
      build: buildBloc,
      setUp: () => stubBayar(
        hasil: Right(
          BillProgress(
            dueDate: DateTime(2026, 8, 25),
            installmentsPaid: 3,
            status: BillStatus.completed,
          ),
        ),
      ),
      act: (bloc) => bloc.add(_bayar()),
      verify: (_) {
        verify(() => mockScheduler.cancelFor(7)).called(1);
        // Tagihan lain di daftar aktif tetap harus ter-refresh.
        verifyReschedule(1);
      },
    );

    blocTest<BillsBloc, BillsState>(
      'BillMarkedPaid → masih active → cancelFor TIDAK dipanggil, '
      'rescheduleAll TETAP dipanggil',
      build: buildBloc,
      setUp: stubBayar,
      act: (bloc) => bloc.add(_bayar()),
      verify: (_) {
        verifyNever(() => mockScheduler.cancelFor(any()));
        verifyReschedule(1);
      },
    );
  });

  // ── (f) INTEGRASI: gerbang M1 di jalur tagihan, usecase ASLI ───────────
  //
  // Test lain di file ini memakai `MockPayBillUseCase`, jadi gerbang M1-nya
  // tidak pernah dieksekusi. Grup ini merangkai PayBillUseCase yang SEBENARNYA.
  group('(f) gerbang M1 berlaku lewat BillsBloc (usecase asli)', () {
    late MockBudgetRepository mockBudget;

    setUp(() {
      mockBudget = MockBudgetRepository();
      when(
        () => mockBillRepository.payBill(
          billId: any(named: 'billId'),
          seen: any(named: 'seen'),
          transaction: any(named: 'transaction'),
        ),
      ).thenAnswer((_) async => Right(_sesudah));
    });

    BillsBloc buildBlocWithRealUsecase() => BillsBloc(
      watchActiveBills: mockWatchActiveBills,
      createBill: mockCreateBill,
      updateBill: mockUpdateBill,
      deleteBill: mockDeleteBill,
      billRepository: mockBillRepository,
      payBill: PayBillUseCase(mockBillRepository, FixedExpenseGate(mockBudget)),
      reminderScheduler: mockScheduler,
      reminderSettings: mockReminderSettings,
    );

    group('tabel kebenaran isFixed — jalur BillMarkedPaid', () {
      // Oracle ditulis LITERAL, diturunkan dari spec §6.1.
      // DILARANG memanggil coveredUpfront() di sini: oracle yang memakai fungsi
      // produksi membandingkan fungsi dengan dirinya sendiri dan tetap hijau
      // walau aturannya salah.
      for (final isFixedNeed in [true, false]) {
        for (final recurrence in Recurrence.values) {
          for (final fixedExpenses in [0, 500000]) {
            for (final includeAsFixed in [true, false]) {
              final expected =
                  includeAsFixed &&
                  isFixedNeed &&
                  recurrence == Recurrence.monthly &&
                  fixedExpenses > 0;

              blocTest<BillsBloc, BillsState>(
                'isFixedNeed=$isFixedNeed recurrence=${recurrence.name} '
                'fixedExpenses=$fixedExpenses includeAsFixed=$includeAsFixed '
                '→ isFixed=$expected',
                build: buildBlocWithRealUsecase,
                setUp: () {
                  when(() => mockBillRepository.getBillById(any())).thenAnswer(
                    (_) async => Right(
                      _bill.copyWith(
                        isFixedNeed: isFixedNeed,
                        recurrence: recurrence,
                      ),
                    ),
                  );
                  when(() => mockBudget.getBudgetSettings()).thenAnswer(
                    (_) async => Right(
                      BudgetSettingsEntity(
                        monthlyIncome: 3000000,
                        paymentDate: 25,
                        emergencyFundPct: 0.10,
                        // fixedExpenses adalah getter = jumlah breakdown.
                        rentExpense: fixedExpenses,
                        createdAt: DateTime(2026, 1, 1),
                      ),
                    ),
                  );
                },
                act: (bloc) => bloc.add(_bayar(includeAsFixed: includeAsFixed)),
                verify: (_) {
                  final entity =
                      verify(
                            () => mockBillRepository.payBill(
                              billId: 7,
                              seen: _sebelum,
                              transaction: captureAny(named: 'transaction'),
                            ),
                          ).captured.single
                          as TransactionEntity;
                  expect(entity.isFixed, expected);
                },
              );
            }
          }
        }
      }
    });
  });

  group('BillsState — kanal galat tulis (§2.3)', () {
    const galat = BillActionFailure(
      aksi: BillWriteAction.delete,
      failure: CacheFailure('db mati'),
      seq: 1,
      billId: 7,
    );

    test('copyWith membawa actionFailure', () {
      const awal = BillsState(status: BillsStatus.success);
      expect(awal.copyWith(actionFailure: galat).actionFailure, galat);
    });

    test('copyWith TANPA argumen mempertahankan actionFailure', () {
      const s = BillsState(status: BillsStatus.success, actionFailure: galat);
      expect(s.copyWith(bills: const []).actionFailure, galat);
    });

    test('clearActionFailure mengosongkannya', () {
      const s = BillsState(status: BillsStatus.success, actionFailure: galat);
      expect(s.copyWith(clearActionFailure: true).actionFailure, isNull);
    });

    test('actionFailure ikut props — dua state beda galat TIDAK sama', () {
      const a = BillsState(actionFailure: galat);
      const b = BillsState(
        actionFailure: BillActionFailure(
          aksi: BillWriteAction.delete,
          failure: CacheFailure('db mati'),
          seq: 2,
          billId: 7,
        ),
      );
      expect(
        a,
        isNot(b),
        reason:
            'seq WAJIB masuk props — tanpa itu kegagalan '
            'kedua yang identik tak pernah terlihat konsumen',
      );
    });

    test('clearActionFailure TIDAK menyentuh kanal muat', () {
      const s = BillsState(
        status: BillsStatus.failure,
        failure: CacheFailure('gagal muat'),
        actionFailure: galat,
      );
      final hasil = s.copyWith(clearActionFailure: true);
      expect(hasil.failure, isNotNull);
      expect(hasil.status, BillsStatus.failure);
    });
  });

  group('kanal galat tulis (§2.4)', () {
    /// Matcher bersama: kegagalan tulis WAJIB muncul di `actionFailure` dengan
    /// `Failure` PERSIS yang diharapkan (bukan cuma `aksi`/`billId` — dua
    /// titik dengan `Failure` berbeda yang tertukar HARUS terlihat), dan
    /// kanal muat (`status` + `failure`) WAJIB tetap bersih.
    Matcher gagalTulis(BillWriteAction aksi, Failure failure, {int? billId}) =>
        isA<BillsState>()
            .having((s) => s.actionFailure?.aksi, 'aksi', aksi)
            .having((s) => s.actionFailure?.billId, 'billId', billId)
            .having((s) => s.actionFailure?.failure, 'failure asli', failure)
            .having((s) => s.status, 'status', BillsStatus.success)
            .having((s) => s.failure, 'failure', isNull);

    const seedSukses = BillsState(status: BillsStatus.success);

    blocTest<BillsBloc, BillsState>(
      'titik 1 — createBill gagal',
      build: buildBloc,
      seed: () => seedSukses,
      setUp: () => when(
        () => mockCreateBill(any()),
      ).thenAnswer((_) async => const Left(CacheFailure('db mati'))),
      act: (bloc) => bloc.add(BillAdded(_makeBillModel())),
      expect: () => [
        gagalTulis(BillWriteAction.add, const CacheFailure('db mati')),
      ],
    );

    blocTest<BillsBloc, BillsState>(
      'titik 2 — updateBill gagal',
      build: buildBloc,
      seed: () => seedSukses,
      setUp: () => when(
        () => mockUpdateBill(
          id: any(named: 'id'),
          seen: any(named: 'seen'),
          model: any(named: 'model'),
        ),
      ).thenAnswer((_) async => const Left(CacheFailure('db mati'))),
      act: (bloc) =>
          bloc.add(BillUpdated(id: 7, seen: _seen, model: _makeBillModel())),
      expect: () => [
        gagalTulis(BillWriteAction.update, const CacheFailure('db mati')),
      ],
    );

    blocTest<BillsBloc, BillsState>(
      'titik 3 — deleteBill gagal, membawa billId untuk aksi "Coba lagi"',
      build: buildBloc,
      seed: () => seedSukses,
      setUp: () => when(
        () => mockDeleteBill(any()),
      ).thenAnswer((_) async => const Left(CacheFailure('db mati'))),
      act: (bloc) => bloc.add(const BillDeleted(7)),
      expect: () => [
        gagalTulis(
          BillWriteAction.delete,
          const CacheFailure('db mati'),
          billId: 7,
        ),
      ],
    );

    for (final (nama, siapkan, failure) in <(String, void Function(), Failure)>[
      (
        'getBillById gagal → galat aslinya diteruskan',
        () => when(
          () => mockBillRepository.getBillById(any()),
        ).thenAnswer((_) async => const Left(CacheFailure('db mati'))),
        const CacheFailure('db mati'),
      ),
      (
        'tagihan tak ditemukan → BillChangedFailure',
        () => when(
          () => mockBillRepository.getBillById(any()),
        ).thenAnswer((_) async => const Right(null)),
        const BillChangedFailure(),
      ),
      (
        'payBill gagal',
        () => stubBayar(hasil: const Left(CacheFailure('bayar gagal'))),
        const CacheFailure('bayar gagal'),
      ),
    ]) {
      blocTest<BillsBloc, BillsState>(
        'markPaid: $nama',
        build: buildBloc,
        seed: () => seedSukses,
        setUp: siapkan,
        act: (bloc) => bloc.add(_bayar()),
        expect: () => [
          gagalTulis(BillWriteAction.markPaid, failure, billId: 7),
        ],
      );
    }

    blocTest<BillsBloc, BillsState>(
      'seq NAIK di kegagalan kedua yang isinya identik',
      build: buildBloc,
      seed: () => seedSukses,
      setUp: () => when(
        () => mockDeleteBill(any()),
      ).thenAnswer((_) async => const Left(CacheFailure('db mati'))),
      act: (bloc) async {
        bloc.add(const BillDeleted(7));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const BillDeleted(7));
      },
      expect: () => [
        isA<BillsState>().having((s) => s.actionFailure?.seq, 'seq', 1),
        isA<BillsState>().having((s) => s.actionFailure?.seq, 'seq', 2),
      ],
    );

    blocTest<BillsBloc, BillsState>(
      'stream memancar ulang → actionFailure DIBERSIHKAN',
      build: buildBloc,
      seed: () => const BillsState(
        status: BillsStatus.success,
        actionFailure: BillActionFailure(
          aksi: BillWriteAction.delete,
          failure: CacheFailure('db mati'),
          seq: 1,
        ),
      ),
      setUp: () => when(() => mockWatchActiveBills(any())).thenAnswer(
        (_) => Stream<Either<Failure, List<BillEntity>>>.value(
          Right([_makeBill(id: 1)]),
        ),
      ),
      act: (bloc) => bloc.add(const BillsSubscribed()),
      expect: () => [
        isA<BillsState>().having(
          (s) => s.status,
          'status',
          BillsStatus.loading,
        ),
        isA<BillsState>()
            .having((s) => s.actionFailure, 'actionFailure', isNull)
            .having((s) => s.status, 'status', BillsStatus.success),
      ],
    );

    for (final (nama, siapkan, event)
        in <(String, void Function(), BillsEvent)>[
          ('markPaid', stubBayar, _bayar()),
          (
            'undo',
            () => stubUrungkan(const Right(null)),
            BillPaymentUndone(_snapshotUndo()),
          ),
        ]) {
      blocTest<BillsBloc, BillsState>(
        '$nama sukses → actionFailure lama DIBERSIHKAN',
        build: buildBloc,
        seed: () => const BillsState(
          status: BillsStatus.success,
          actionFailure: BillActionFailure(
            aksi: BillWriteAction.delete,
            failure: CacheFailure('db mati'),
            seq: 1,
            billId: 9,
          ),
        ),
        setUp: siapkan,
        act: (bloc) => bloc.add(event),
        expect: () => [
          isA<BillsState>()
              .having((s) => s.status, 'status', BillsStatus.success)
              .having((s) => s.actionFailure, 'actionFailure', isNull),
        ],
      );
    }
  });
}
