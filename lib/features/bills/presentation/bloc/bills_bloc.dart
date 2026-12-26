import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_scheduler.dart';
import 'package:penyintas_app/features/bills/data/datasources/bill_reminder_settings_datasource.dart';
import 'package:penyintas_app/features/bills/data/models/bill_model.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_entity.dart';
import 'package:penyintas_app/features/bills/domain/entities/bill_progress.dart';
import 'package:penyintas_app/features/bills/domain/repositories/bill_repository.dart';
import 'package:penyintas_app/features/bills/domain/usecases/create_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/delete_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/pay_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/represented_by_fixed_expenses.dart';
import 'package:penyintas_app/features/bills/domain/usecases/update_bill_usecase.dart';
import 'package:penyintas_app/features/bills/domain/usecases/watch_active_bills_usecase.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:uuid/uuid.dart';

part 'bills_event.dart';
part 'bills_state.dart';

class BillsBloc extends Bloc<BillsEvent, BillsState> {
  BillsBloc({
    required WatchActiveBillsUseCase watchActiveBills,
    required CreateBillUseCase createBill,
    required UpdateBillUseCase updateBill,
    required DeleteBillUseCase deleteBill,
    required BillRepository billRepository,
    required PayBillUseCase payBill,
    required BillReminderScheduler reminderScheduler,
    required BillReminderSettingsDatasource reminderSettings,
  }) : _watchActiveBills = watchActiveBills,
       _createBill = createBill,
       _updateBill = updateBill,
       _deleteBill = deleteBill,
       _billRepository = billRepository,
       _payBill = payBill,
       _reminderScheduler = reminderScheduler,
       _reminderSettings = reminderSettings,
       super(const BillsState()) {
    on<BillsSubscribed>(_onSubscribed, transformer: restartable());
    on<BillAdded>(_onAdded);
    on<BillUpdated>(_onUpdated);
    on<BillDeleted>(_onDeleted);
    on<BillMarkedPaid>(_onMarkedPaid);
    on<BillPaymentUndone>(_onPaymentUndone);
  }

  final WatchActiveBillsUseCase _watchActiveBills;
  final CreateBillUseCase _createBill;
  final UpdateBillUseCase _updateBill;
  final DeleteBillUseCase _deleteBill;
  final BillRepository _billRepository;
  final PayBillUseCase _payBill;
  final BillReminderScheduler _reminderScheduler;
  final BillReminderSettingsDatasource _reminderSettings;

  static const _uuid = Uuid();

  /// Penghitung monoton untuk `BillActionFailure.seq`. Lihat dartdoc `seq`.
  int _actionSeq = 0;

  /// Pemancaran kegagalan AKSI TULIS. SENGAJA tidak menyentuh `status`
  /// maupun `failure`: keduanya milik stream muat, dan mencampurinya adalah
  /// bug yang perbaikan ini tutup — gagal menulis pernah membuat seluruh
  /// daftar lenyap dan menyalahkan "gagal memuat".
  BillsState _gagalAksi(BillWriteAction aksi, Failure f, {int? billId}) =>
      state.copyWith(
        actionFailure: BillActionFailure(
          aksi: aksi,
          failure: f,
          seq: ++_actionSeq,
          billId: billId,
        ),
      );

  static void _log(Object e, StackTrace s) {
    try {
      FirebaseCrashlytics.instance.recordError(e, s);
    } catch (_) {}
  }

  /// Reschedule pengingat dari daftar bill aktif TERKINI (Task 6.2) — BUKAN
  /// `state.bills`, yang saat handler ini jalan mungkin belum ter-refresh via
  /// stream `watchActiveBills` (race async). Non-fatal: kegagalan jadwal
  /// TIDAK boleh menggagalkan operasi bill yang sudah sukses — dibungkus
  /// try/catch, jangan emit failure karenanya.
  Future<void> _reschedule() async {
    try {
      final result = await _watchActiveBills(const NoParams()).first;
      final bills = result.fold((_) => null, (list) => list);
      if (bills == null) return; // gagal baca → skip diam-diam
      final settings = await _reminderSettings.read();
      await _reminderScheduler.rescheduleAll(
        bills,
        globalDaysBefore: settings.daysBefore,
        globalHour: settings.hour,
      );
    } catch (e, s) {
      _log(e, s);
    }
  }

  /// Batalkan pengingat SATU bill secara EKSPLISIT (F3) — dipakai saat bill
  /// keluar dari `activeBills` (dihapus, atau mark-paid → completed) sehingga
  /// [_reschedule] TAK BISA membatalkan notif lamanya (bill itu sudah tak ada
  /// di snapshot yang dibaca [_reschedule]) → tanpa ini notif jadi yatim.
  /// Non-fatal, sama seperti [_reschedule].
  Future<void> _cancelReminder(int billId) async {
    try {
      await _reminderScheduler.cancelFor(billId);
    } catch (e, s) {
      _log(e, s);
    }
  }

  Future<void> _onSubscribed(
    BillsSubscribed event,
    Emitter<BillsState> emit,
  ) async {
    emit(state.copyWith(status: BillsStatus.loading));
    await emit.forEach<Either<Failure, List<BillEntity>>>(
      _watchActiveBills(const NoParams()),
      onData: (either) => either.fold(
        (f) => state.copyWith(status: BillsStatus.failure, failure: f),
        (bills) => state.copyWith(
          status: BillsStatus.success,
          bills: bills,
          clearFailure: true,
          clearActionFailure: true,
        ),
      ),
      onError: (e, s) {
        _log(e, s);
        return state.copyWith(
          status: BillsStatus.failure,
          failure: const CacheFailure('Gagal memuat tagihan.'),
        );
      },
    );
  }

  Future<void> _onAdded(BillAdded event, Emitter<BillsState> emit) async {
    final result = await _createBill(event.bill);
    await result.fold(
      (f) async => emit(_gagalAksi(BillWriteAction.add, f)),
      // sukses: stream watchActive akan re-emit daftar terbaru otomatis;
      // reschedule (Task 6.2) pakai snapshot terkini agar bill baru ikut.
      (_) => _reschedule(),
    );
  }

  Future<void> _onUpdated(BillUpdated event, Emitter<BillsState> emit) async {
    final result = await _updateBill(
      id: event.id,
      seen: event.seen,
      model: event.model,
    );
    await result.fold(
      (f) async => emit(_gagalAksi(BillWriteAction.update, f)),
      (_) => _reschedule(),
    );
  }

  Future<void> _onDeleted(BillDeleted event, Emitter<BillsState> emit) async {
    final result = await _deleteBill(event.id);
    await result.fold(
      (f) async =>
          emit(_gagalAksi(BillWriteAction.delete, f, billId: event.id)),
      // F3: bill terhapus TIDAK ADA lagi di activeBills → rescheduleAll TAK
      // BISA membatalkan notif lamanya. cancelFor EKSPLISIT wajib, kalau
      // tidak notif jadi yatim (tetap tampil utk bill yang sudah dihapus).
      (_) => _cancelReminder(event.id),
    );
  }

  /// "Tandai lunas" (spec §5). Transaksi dan majunya tagihan tersimpan sekaligus
  /// atau tidak sama sekali; pengingat baru disentuh sesudah itu berhasil.
  Future<void> _onMarkedPaid(
    BillMarkedPaid event,
    Emitter<BillsState> emit,
  ) async {
    void gagal(Failure f) =>
        emit(_gagalAksi(BillWriteAction.markPaid, f, billId: event.billId));

    // Hanya untuk kategori dan bentuk tagihan; yang diperiksa saat membayar
    // tetap `event.seen`.
    final bacaan = await _billRepository.getBillById(event.billId);
    final galat = bacaan.fold<Failure?>((f) => f, (_) => null);
    if (galat != null) return gagal(galat);
    final bill = bacaan.getOrElse(() => null);
    if (bill == null) return gagal(const BillChangedFailure());

    TransactionEntity? transaksi;
    if (!event.optOutTransaction) {
      final now = DateTime.now();
      transaksi = TransactionEntity(
        id: _uuid.v4(),
        amount: event.actualAmount,
        // decoupling §4.2: category dari bill.
        category: bill.category,
        type: TransactionType.expense,
        date: event.paidDate,
        // decoupling: isFixed dari EVENT, BUKAN derive category=='fixed', lalu
        // disempitkan oleh bentuk tagihan. Paruh `fixedExpenses > 0` milik
        // `FixedExpenseGate`; jangan disalin ke sini.
        isFixed: event.includeAsFixed && representedByFixedExpenses(bill),
        isSynced: false,
        createdAt: now,
        updatedAt: now,
        // link untuk undo (K1/K2).
        sourceBillId: event.billId,
      );
    }

    final hasil = await _payBill(
      billId: event.billId,
      seen: event.seen,
      transaction: transaksi,
    );
    await hasil.fold((f) async => gagal(f), (sesudah) async {
      await _reschedule();
      // F3: tagihan yang tamat keluar dari activeBills, jadi [_reschedule] tak
      // bisa membatalkan notif lamanya.
      if (sesudah.status == BillStatus.completed) {
        await _cancelReminder(event.billId);
      }
      emit(
        state.copyWith(
          status: BillsStatus.success,
          lastUndo: UndoSnapshot(
            billId: event.billId,
            before: event.seen,
            after: sesudah,
            txId: transaksi?.id,
          ),
          clearActionFailure: true,
        ),
      );
    });
  }

  /// "Batal lunas" / undo (spec §6.5): tagihan kembali PERSIS seperti sebelum
  /// dibayar (bukan hitung mundur, supaya anchor akhir bulan tidak bergeser) dan
  /// transaksinya dihapus, dalam satu operasi.
  Future<void> _onPaymentUndone(
    BillPaymentUndone event,
    Emitter<BillsState> emit,
  ) async {
    final snap = event.snapshot;
    final hasil = await _billRepository.undoBillPayment(
      billId: snap.billId,
      expected: snap.after,
      restoreTo: snap.before,
      txId: snap.txId,
    );
    await hasil.fold(
      (f) async => emit(
        _gagalAksi(
          BillWriteAction.undoPayment,
          f,
          billId: snap.billId,
          // Tawaran yang takkan pernah berhasil dicabut; galat lain masih bisa
          // dicoba lagi.
        ).copyWith(clearUndo: f is BillChangedFailure),
      ),
      (_) async {
        await _reschedule();
        emit(
          state.copyWith(
            status: BillsStatus.success,
            clearUndo: true,
            clearActionFailure: true,
          ),
        );
      },
    );
  }
}
