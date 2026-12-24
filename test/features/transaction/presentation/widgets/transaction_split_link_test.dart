import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/features/goal/domain/usecases/load_goals_usecase.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/update_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/edit_transaction_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/transaction_list_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/pages/transaction_list_page.dart';
import 'package:penyintas_app/features/transaction/presentation/widgets/edit_transaction_sheet.dart';
import 'package:penyintas_app/features/transaction/presentation/widgets/transaction_detail_sheet.dart';
import 'package:penyintas_app/features/transaction/presentation/widgets/transaction_item.dart';

import '../../../split/split_test_fixtures.dart';
import '../../../split/presentation/split_test_app.dart';

class _ListBloc extends MockBloc<TransactionListEvent, TransactionListState>
    implements TransactionListBloc {}

class _Update extends Mock implements UpdateTransactionUseCase {}

class _Watch extends Mock implements WatchSplit {}

class _Goals extends Mock implements LoadGoalsUseCase {}

TransactionEntity _tx(
  String id, {
  String? sourceSplitId,
  String category = 'food',
  String? note,
}) => TransactionEntity(
  id: id,
  amount: 30000,
  category: category,
  type: TransactionType.expense,
  date: DateTime(2026, 9, 24, 12),
  isFixed: false,
  isSynced: false,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
  sourceSplitId: sourceSplitId,
  note: note,
);

final txSplit = _tx('split_s1', sourceSplitId: 's1');
final txBiasa = _tx('tx-1');

SplitRecord _rekam() {
  final m = splitRata();
  return SplitRecord(
    header: m.toHeader(isRecorded: true),
    payload: (m.decodePayload() as SplitDecodeOk).payload,
  );
}

void main() {
  late AppLocalizations l10n;
  late _ListBloc listBloc;
  late EditTransactionBloc bloc;
  final sl = GetIt.instance;

  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
  });
  setUp(() {
    listBloc = _ListBloc();
    whenListen(
      listBloc,
      const Stream<TransactionListState>.empty(),
      initialState: const TransactionListLoading(),
    );
  });

  Future<void> pasangDetail(
    WidgetTester tester, {
    required TransactionEntity tx,
    required void Function(TransactionEntity)? onDuplicate,
  }) async {
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        home: BlocProvider<TransactionListBloc>.value(
          value: listBloc,
          child: Scaffold(
            body: TransactionDetailSheet(
              transaction: tx,
              onDuplicate: onDuplicate,
              onEdit: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pasangItem(WidgetTester tester, TransactionEntity tx) async {
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        home: Scaffold(body: TransactionItem(transaction: tx)),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Sheet edit dengan bloc SUNGGUHAN; numpad otomatis (post-frame) ikut
  /// terbuka bila tak dikunci. Layar 400x1000 supaya seluruh isi sheet tampil;
  /// layar pendek diuji di `edit_transaction_sheet_overflow_test.dart`.
  Future<void> pasangEdit(
    WidgetTester tester, {
    required TransactionEntity tx,
    String? splitLockTitle,
    bool splitOriginUnopenable = false,
  }) async {
    layarSempit(tester, lebar: 400, tinggi: 1000);
    bloc = EditTransactionBloc(updateTransaction: _Update(), initial: tx);
    addTearDown(bloc.close);
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        home: Scaffold(
          body: BlocProvider<EditTransactionBloc>.value(
            value: bloc,
            child: EditTransactionSheet(
              splitLockTitle: splitLockTitle,
              splitOriginUnopenable: splitOriginUnopenable,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'T24.4 · P8: Duplikat TAK tampil untuk split_* (onDuplicate null), TAMPIL untuk transaksi biasa',
    (tester) async {
      await pasangDetail(tester, tx: txSplit, onDuplicate: null);
      expect(find.text(l10n.txDetailDuplicate), findsNothing);
      await pasangDetail(tester, tx: txBiasa, onDuplicate: (_) {});
      expect(find.text(l10n.txDetailDuplicate), findsOneWidget);
    },
  );

  testWidgets('T24.5 · chip PATUNGAN hanya untuk split_*', (tester) async {
    await pasangItem(tester, txSplit);
    expect(find.text(l10n.txSplitChip), findsOneWidget);
    await pasangItem(tester, txBiasa);
    expect(find.text(l10n.txSplitChip), findsNothing);
  });

  testWidgets(
    'T24.10 · V8: chip PATUNGAN ukuran Caption (12) dan kontras ≥ 4,5:1, terang & gelap',
    (tester) async {
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          splitTestApp(
            l10n: l10n,
            dark: dark,
            home: Scaffold(body: TransactionItem(transaction: txSplit)),
          ),
        );
        await tester.pumpAndSettle();
        final w = tester.widget<Text>(find.text(l10n.txSplitChip));
        expect(w.style!.fontSize, AppTextStyles.caption.fontSize);
        expect(
          rasioKontras(
            w.style!.color!,
            dark ? AppColors.surfaceDark : AppColors.surfaceLight,
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'dark=$dark',
        );
      }
    },
  );

  testWidgets(
    'T24.11 · item split berkategori panjang, 320x568 skala teks 2,0: tanpa overflow, jam & chip tetap tampil',
    (tester) async {
      layarSempit(tester, lebar: 320, tinggi: 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final tx = _tx(
        'split_s1',
        sourceSplitId: 's1',
        category: 'kategori_buatan_sendiri_dengan_nama_sangat_panjang',
        note: 'Makan malam ramai-ramai',
      );
      await pasangItem(tester, tx);
      expect(tester.takeException(), isNull);
      expect(find.text(l10n.txSplitChip), findsOneWidget);
      expect(find.text('12:00'), findsOneWidget);
      final layar = Offset.zero & tester.view.physicalSize / 3;
      for (final f in [find.text(l10n.txSplitChip), find.text('12:00')]) {
        expect(layar.contains(tester.getTopLeft(f)), isTrue);
        expect(layar.contains(tester.getBottomRight(f)), isTrue);
      }
    },
  );

  testWidgets(
    'T24.6 · E9 terkunci: numpad tak terbuka otomatis; tap nominal/tanggal/tipe tak berefek; keterangan tampil',
    (tester) async {
      await pasangEdit(tester, tx: txSplit, splitLockTitle: 'Warung');
      expect(find.text(l10n.txSplitLockedNote('Warung')), findsOneWidget);
      // Numpad sheet edit = `_EditNumpadSheet` privat; penandanya "Selesai".
      expect(find.text(l10n.txDoneBtn), findsNothing); // tak dibuka otomatis
      await tester.tap(find.text(l10n.txNominalLabel)); // kartu nominal
      await tester.pumpAndSettle();
      expect(find.text(l10n.txDoneBtn), findsNothing);

      // Tanggal: gulir dulu supaya tap BENAR-BENAR mengenai sasaran; satu-satunya
      // penghalang tinggal IgnorePointer (dibuktikan lewat sabotase).
      final tanggal = find.byIcon(Icons.calendar_month_outlined);
      await tester.ensureVisible(tanggal);
      await tester.pumpAndSettle();
      await tester.tap(tanggal);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);

      // Tipe: lawan dari tipe aktif (expense) = Pemasukan.
      final sebelum = bloc.state;
      final tipe = find.text(l10n.txIncomeLabel);
      await tester.ensureVisible(tipe);
      await tester.pumpAndSettle();
      await tester.tap(tipe);
      await tester.pump();
      expect(bloc.state, sebelum);
    },
  );

  testWidgets(
    'T24.6b · terkunci: kartu nominal tak lagi menjanjikan ketuk-ubah (ikon edit hilang); tak terkunci tetap ada',
    (tester) async {
      await pasangEdit(tester, tx: txSplit, splitLockTitle: 'Warung');
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      await pasangEdit(tester, tx: txBiasa, splitOriginUnopenable: true);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    },
  );

  testWidgets(
    'T24.6c · terkunci: catatan tetap terisi dari transaksi (hanya numpad yang dilewati)',
    (tester) async {
      await pasangEdit(
        tester,
        tx: _tx('split_s1', sourceSplitId: 's1', note: 'Makan bareng'),
        splitLockTitle: 'Warung',
      );
      expect(find.text('Makan bareng'), findsOneWidget);
      expect(find.text(l10n.txDoneBtn), findsNothing);
    },
  );

  testWidgets('T24.7 · E9: kategori & catatan TETAP bisa diubah', (
    tester,
  ) async {
    await pasangEdit(tester, tx: txSplit, splitLockTitle: 'Warung');
    // `_EditCategoryGrid` menampilkan slug UPPERCASE, bukan label l10n.
    await tester.tap(find.text('TRANSPORT'));
    await tester.pump();
    expect((bloc.state as EditTransactionInProgress).category, 'transport');
  });

  testWidgets(
    'T24.8 · E11: split asal tak bisa dibuka → nominal BISA diedit + keterangan',
    (tester) async {
      await pasangEdit(tester, tx: txSplit, splitOriginUnopenable: true);
      expect(find.text(l10n.txSplitOriginUnopenable), findsOneWidget);
      expect(
        find.text(l10n.txDoneBtn),
        findsOneWidget,
      ); // perilaku lama: numpad terbuka otomatis
    },
  );

  testWidgets(
    'T24.9 · regresi: transaksi biasa → numpad terbuka otomatis, tanpa keterangan',
    (tester) async {
      await pasangEdit(tester, tx: txBiasa);
      expect(find.text(l10n.txDoneBtn), findsOneWidget);
      expect(find.text(l10n.txSplitLockedNote('Warung')), findsNothing);
      expect(find.text(l10n.txSplitOriginUnopenable), findsNothing);
    },
  );

  group('T24.12 · sambungan TransactionListPage', () {
    late _Watch watch;
    late _Goals goals;

    setUp(() {
      watch = _Watch();
      goals = _Goals();
      when(
        () => goals(const NoParams()),
      ).thenAnswer((_) async => const Right([]));
      when(
        () => watch('s1'),
      ).thenAnswer((_) => Stream.value(Right(SplitLoaded(_rekam()))));
      sl
        ..registerFactory<WatchSplit>(() => watch)
        ..registerFactory<LoadGoalsUseCase>(() => goals)
        ..registerFactory<UpdateTransactionUseCase>(_Update.new);
      final semua = [
        _tx('split_s1', sourceSplitId: 's1', note: 'Warung patungan'),
        _tx('tx-1', note: 'Kopi pagi'),
      ];
      whenListen(
        listBloc,
        const Stream<TransactionListState>.empty(),
        initialState: TransactionListLoaded(
          transactions: semua,
          filtered: semua,
          totalSpent: 60000,
          typeFilter: null,
          from: DateTime(2026, 9, 1),
          to: DateTime(2026, 9, 30),
        ),
      );
    });
    tearDown(sl.reset);

    // Halaman daftar punya animasi tak berujung (pumpAndSettle timeout) —
    // pump berjangka cukup untuk animasi sheet.
    Future<void> tenang(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> pasangHalaman(WidgetTester tester) async {
      layarSempit(
        tester,
        lebar: 800,
        tinggi: 1000,
      ); // lebar: baris judul/ringkasan halaman overflow di font uji (Ahem) bila sempit
      final router = GoRouter(
        initialLocation: '/transactions',
        routes: [
          GoRoute(
            path: '/transactions',
            builder: (_, _) => BlocProvider<TransactionListBloc>.value(
              value: listBloc,
              child: const TransactionListPage(),
            ),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (_, _) => const Scaffold(body: Text('DASH')),
          ),
        ],
      );
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router));
      await tenang(tester);
    }

    Future<bool> nominalBisaDiubah(WidgetTester tester) async {
      final b = tester
          .element(find.byType(EditTransactionSheet))
          .read<EditTransactionBloc>();
      b.add(const EditAmountChanged(1));
      await tester.pump();
      return (b.state as EditTransactionInProgress).amount == 1;
    }

    testWidgets(
      'transaksi split_* membuka detail TANPA Duplikat; biasa tetap ada; Edit split → keterangan terkunci',
      (tester) async {
        await pasangHalaman(tester);
        await tester.tap(find.text('Kopi pagi'));
        await tenang(tester);
        expect(find.text(l10n.txDetailDuplicate), findsOneWidget);
        await tester.tapAt(const Offset(200, 20)); // tutup lewat barrier
        await tenang(tester);
        expect(find.byType(TransactionDetailSheet), findsNothing);

        await tester.tap(find.text('Warung patungan'));
        await tenang(tester);
        expect(find.byType(TransactionDetailSheet), findsOneWidget);
        expect(find.text(l10n.txDetailDuplicate), findsNothing);

        await tester.tap(find.text(l10n.txDetailEdit));
        await tenang(tester);
        expect(find.byType(EditTransactionSheet), findsOneWidget);
        expect(find.text(l10n.txSplitLockedNote('Warung')), findsOneWidget);
        expect(find.text(l10n.txDoneBtn), findsNothing);
        expect(await nominalBisaDiubah(tester), isFalse); // #302
      },
    );

    testWidgets('Edit transaksi biasa → tanpa keterangan terkunci', (
      tester,
    ) async {
      await pasangHalaman(tester);
      await tester.tap(find.text('Kopi pagi'));
      await tenang(tester);
      await tester.tap(find.text(l10n.txDetailEdit));
      await tenang(tester);
      expect(find.byType(EditTransactionSheet), findsOneWidget);
      expect(find.text(l10n.txSplitLockedNote('Warung')), findsNothing);
      expect(await nominalBisaDiubah(tester), isTrue); // #302
    });
  });

  testWidgets('U7 · chip PATUNGAN yang turun baris sejajar label kategori', (
    tester,
  ) async {
    layarSempit(tester, lebar: 230, tinggi: 568);
    await pasangItem(tester, txSplit);
    final label = find.text(l10n.categoryFood.toUpperCase());
    final chip = find
        .ancestor(
          of: find.text(l10n.txSplitChip),
          matching: find.byType(Container),
        )
        .first;
    expect(
      tester.getTopLeft(chip).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(label).dy),
      reason: 'prasyarat: chip memang turun baris',
    );
    expect(tester.getTopLeft(chip).dx, tester.getTopLeft(label).dx);
  });

  testWidgets('X1 · grid kategori sheet edit memakai label bahasa aplikasi', (
    tester,
  ) async {
    await pasangEdit(tester, tx: txSplit, splitLockTitle: 'Warung');
    for (final label in [
      l10n.categoryFood,
      l10n.categoryTransport,
      l10n.categoryShopping,
    ]) {
      expect(find.text(label.toUpperCase()), findsOneWidget, reason: label);
    }
    expect(find.text('SHOPPING'), findsNothing);
  });
}
