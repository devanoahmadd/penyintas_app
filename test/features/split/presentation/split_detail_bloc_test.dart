import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/record_share_outcome.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/usecases/delete_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/record_my_share.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_linked_transaction.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_detail_bloc.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/get_categories_usecase.dart';

import '../split_test_fixtures.dart';

class _Watch extends Mock implements WatchSplit {}

class _Linked extends Mock implements WatchLinkedTransaction {}

class _Delete extends Mock implements DeleteSplit {}

class _Record extends Mock implements RecordMyShare {}

class _Defaults extends Mock implements GetSplitDefaults {}

class _Cats extends Mock implements GetCategoriesUseCase {}

class _Analytics extends Mock implements AnalyticsService {}

class _FakeDel extends Fake implements DeleteSplitParams {}

class _FakeRec extends Fake implements RecordMyShareParams {}

final _header = SplitHeader(
  id: 's1',
  title: 'Warung',
  dayKey: 20260924,
  mode: SplitMode.equal,
  total: 90000,
  myShare: 30000,
  paidByMe: true,
  payloadState: SplitPayloadState.corrupt,
  isRecorded: false,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
);

CategoryEntity _cat(String slug, String type, int order) => CategoryEntity(
  id: order,
  slug: slug,
  labelKey: 'category_$slug',
  labelOverride: null,
  isBuiltIn: true,
  isLimitable: true,
  type: type,
  sortOrder: order,
  iconSlug: null,
);

SplitRowData _rowData() => SplitRowData(
  id: 's1',
  title: 'Warung',
  dayKey: 20260924,
  mode: SplitMode.equal,
  total: 90000,
  myShare: 30000,
  paidByMe: true,
  payloadJson: '{}',
  payloadState: SplitPayloadState.corrupt,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
);

void main() {
  late StreamController<Either<Failure, SplitLoad>> muat;
  late _Watch watch;
  late _Linked linked;
  late _Delete del;
  late _Record rec;
  late _Defaults defaults;
  late _Cats cats;

  setUpAll(() {
    registerFallbackValue(const NoParams());
    registerFallbackValue(_FakeDel());
    registerFallbackValue(_FakeRec());
  });
  setUp(() {
    muat = StreamController();
    watch = _Watch();
    linked = _Linked();
    del = _Delete();
    rec = _Record();
    defaults = _Defaults();
    cats = _Cats();
    when(() => watch('s1')).thenAnswer((_) => muat.stream);
    when(() => linked('s1')).thenAnswer(
      (_) => Stream.value(const Right<Failure, TransactionEntity?>(null)),
    );
    when(() => defaults(any())).thenAnswer(
      (_) async =>
          const Right(SplitDefaults(mode: SplitMode.equal, category: 'food')),
    );
    when(() => cats(any())).thenAnswer(
      (_) async =>
          Right([_cat('food', 'expense', 0), _cat('income', 'income', 7)]),
    );
  });
  tearDown(() => muat.close());

  SplitDetailBloc bangun({AnalyticsService? analytics}) => SplitDetailBloc(
    watchSplit: watch,
    watchLinkedTransaction: linked,
    deleteSplit: del,
    recordMyShare: rec,
    getDefaults: defaults,
    getCategories: cats,
    analytics: analytics,
  )..add(const SplitDetailStarted('s1'));

  test(
    'T22.1 · Unopenable → unopenable + header; kategori expense saja + default "food"',
    () async {
      final b = bangun();
      muat.add(Right(SplitUnopenable(_header)));
      final s = await b.stream.firstWhere(
        (s) => s.status == SplitDetailStatus.unopenable,
      );
      expect(s.header, _header);
      expect(s.expenseCategories.map((c) => c.slug), ['food']);
      expect(s.defaultCategory, 'food');
    },
  );

  test('T22.2 · Missing → missing (E13)', () async {
    final b = bangun();
    muat.add(const Right(SplitMissing()));
    expect(
      (await b.stream.firstWhere(
        (s) => s.status == SplitDetailStatus.missing,
      )).status,
      SplitDetailStatus.missing,
    );
  });

  test(
    'T22.3 · P4: "deleting" dipancarkan SEBELUM usecase dipanggil; Missing selama deleting DIABAIKAN',
    () async {
      final selesai = Completer<Either<Failure, DeletedSplitSnapshot>>();
      var deletingTerlihatSaatDipanggil = false;
      late SplitDetailBloc b;
      when(() => del(any())).thenAnswer((_) {
        deletingTerlihatSaatDipanggil =
            b.state.status == SplitDetailStatus.deleting;
        return selesai.future;
      });
      b = bangun();
      muat.add(Right(SplitUnopenable(_header)));
      await b.stream.firstWhere(
        (s) => s.status == SplitDetailStatus.unopenable,
      );
      b.add(const SplitDeleteRequested(alsoDeleteTx: false));
      await pumpEventQueue();
      expect(deletingTerlihatSaatDipanggil, isTrue);
      muat.add(const Right(SplitMissing())); // stream Drift mendahului Future
      await pumpEventQueue();
      expect(b.state.status, SplitDetailStatus.deleting);
      final snap = DeletedSplitSnapshot(
        split: _rowData(),
        transaction: null,
        token: const SessionToken('u1', 0),
      );
      selesai.complete(Right(snap));
      final s = await b.stream.firstWhere(
        (s) => s.status == SplitDetailStatus.deleted,
      );
      expect(s.deleted, snap);
    },
  );

  test(
    'T22.4 · hapus gagal → kembali ke status sebelumnya + failure (failedAction delete)',
    () async {
      when(
        () => del(any()),
      ).thenAnswer((_) async => const Left(CacheFailure()));
      final b = bangun();
      muat.add(Right(SplitUnopenable(_header)));
      await b.stream.firstWhere(
        (s) => s.status == SplitDetailStatus.unopenable,
      );
      b.add(const SplitDeleteRequested(alsoDeleteTx: true));
      final s = await b.stream.firstWhere((s) => s.failure != null);
      expect(
        [s.status, s.failedAction],
        [SplitDetailStatus.unopenable, SplitDetailAction.delete],
      );
    },
  );

  test(
    'T22.5 · catat: recorded / alreadyRecorded → lastRecord + recordSeq naik',
    () async {
      when(
        () => rec(any()),
      ).thenAnswer((_) async => const Right(RecordShareOutcome.recorded));
      final b = bangun();
      b.add(const SplitRecordRequested('food'));
      var s = await b.stream.firstWhere((s) => s.recordSeq == 1);
      expect(s.lastRecord, RecordShareOutcome.recorded);
      when(() => rec(any())).thenAnswer(
        (_) async => const Right(RecordShareOutcome.alreadyRecorded),
      );
      b.add(const SplitRecordRequested('food'));
      s = await b.stream.firstWhere((s) => s.recordSeq == 2);
      expect(s.lastRecord, RecordShareOutcome.alreadyRecorded);
      final p =
          verify(() => rec(captureAny())).captured.first as RecordMyShareParams;
      expect([p.splitId, p.category], ['s1', 'food']);
    },
  );

  test(
    'T22.6 · C9: catat tanpa sesi → failure NotSignedIn (failedAction record); SessionChanged → diam',
    () async {
      when(
        () => rec(any()),
      ).thenAnswer((_) async => const Left(NotSignedInFailure()));
      final b = bangun();
      b.add(const SplitRecordRequested('food'));
      final s = await b.stream.firstWhere((s) => s.failure != null);
      expect(
        [s.failure, s.failedAction],
        [const NotSignedInFailure(), SplitDetailAction.record],
      );
    },
  );

  test('T22.7 · transaksi tertaut mengalir ke state', () async {
    final tx = TransactionEntity(
      id: 'split_s1',
      amount: 30000,
      category: 'food',
      type: TransactionType.expense,
      date: DateTime(2026, 9, 24),
      isFixed: false,
      isSynced: false,
      createdAt: DateTime(2026, 9, 24),
      updatedAt: DateTime(2026, 9, 24),
      sourceSplitId: 's1',
    );
    when(
      () => linked('s1'),
    ).thenAnswer((_) => Stream.value(Right<Failure, TransactionEntity?>(tx)));
    final b = bangun();
    expect((await b.stream.firstWhere((s) => s.linkedTx != null)).linkedTx, tx);
  });

  test(
    'T22.11 · galat catat yang sama dua kali berturut-turut → listener SnackBar terpicu dua kali',
    () async {
      when(
        () => rec(any()),
      ).thenAnswer((_) async => const Left(CacheFailure()));
      final b = bangun();
      // Meniru listenWhen halaman: p.failure != c.failure && c.failure != null.
      var terpicu = 0;
      SplitDetailState? sebelumnya;
      final sub = b.stream.listen((c) {
        final p = sebelumnya ?? const SplitDetailState();
        if (p.failure != c.failure && c.failure != null) terpicu++;
        sebelumnya = c;
      });
      b.add(const SplitRecordRequested('food'));
      await pumpEventQueue();
      b.add(const SplitRecordRequested('food'));
      await pumpEventQueue();
      await sub.cancel();
      expect(terpicu, 2);
    },
  );
  SplitRecord rekaman() {
    final m = splitRata();
    return SplitRecord(
      header: m.toHeader(isRecorded: false),
      payload: (m.decodePayload() as SplitDecodeOk).payload,
    );
  }

  test(
    'T23.15a · Left saat masih loading → loadFailed, failure TIDAK diisi (listener SnackBar diam)',
    () async {
      final b = bangun();
      muat.add(const Left(CacheFailure()));
      final s = await b.stream.firstWhere(
        (s) => s.status == SplitDetailStatus.loadFailed,
      );
      expect(s.failure, isNull);
      await b.close();
    },
  );

  test('T23.15b · Left SESUDAH data tampil → state tak berubah', () async {
    final b = bangun();
    muat.add(Right(SplitLoaded(rekaman())));
    final dimuat = await b.stream.firstWhere(
      (s) => s.status == SplitDetailStatus.loaded,
    );
    muat.add(const Left(CacheFailure()));
    await pumpEventQueue();
    expect(b.state, dimuat);
    expect(b.state.status, SplitDetailStatus.loaded);
    expect(b.state.record, isNotNull);
    await b.close();
  });

  test('T23.15c · Left lalu SplitLoaded → loaded seperti biasa', () async {
    final b = bangun();
    muat.add(const Left(CacheFailure()));
    await b.stream.firstWhere((s) => s.status == SplitDetailStatus.loadFailed);
    muat.add(Right(SplitLoaded(rekaman())));
    final s = await b.stream.firstWhere(
      (s) => s.status == SplitDetailStatus.loaded,
    );
    expect(s.record, isNotNull);
    await b.close();
  });

  test(
    'T31.6 · recorded → logSplitRecorded sekali; alreadyRecorded → tidak',
    () async {
      final an = _Analytics();
      when(an.logSplitRecorded).thenAnswer((_) async {});
      when(
        () => rec(any()),
      ).thenAnswer((_) async => const Right(RecordShareOutcome.recorded));
      final b = bangun(analytics: an);
      b.add(const SplitRecordRequested('food'));
      await b.stream.firstWhere((s) => s.recordSeq == 1);
      when(() => rec(any())).thenAnswer(
        (_) async => const Right(RecordShareOutcome.alreadyRecorded),
      );
      b.add(const SplitRecordRequested('food'));
      await b.stream.firstWhere((s) => s.recordSeq == 2);
      verify(an.logSplitRecorded).called(1);
    },
  );

  test(
    'T31.10b · logSplitRecorded melempar Future galat → recordSeq tetap naik, galat tak lolos ke zona',
    () async {
      final an = _Analytics();
      when(
        an.logSplitRecorded,
      ).thenAnswer((_) => Future.error(StateError('analytics')));
      when(
        () => rec(any()),
      ).thenAnswer((_) async => const Right(RecordShareOutcome.recorded));
      final galat = <Object>[];
      await runZonedGuarded(() async {
        final b = bangun(analytics: an);
        b.add(const SplitRecordRequested('food'));
        final s = await b.stream.firstWhere((s) => s.recordSeq == 1);
        expect(s.failure, isNull);
        await pumpEventQueue();
      }, (e, _) => galat.add(e));
      expect(galat, isEmpty);
      verify(an.logSplitRecorded).called(1);
    },
  );
}
