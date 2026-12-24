import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_record_sheet.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/session/session_token.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/utils/currency_formatter.dart';
import 'package:penyintas_app/core/theme/app_text_styles.dart';
import 'package:penyintas_app/core/utils/analytics_service.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/deleted_split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/usecases/undo_delete_split.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_detail_bloc.dart';
import 'package:penyintas_app/features/split/presentation/pages/split_detail_page.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_dashed_divider.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_receipt_view.dart';
import 'package:penyintas_app/features/transaction/domain/entities/category_entity.dart';
import 'package:penyintas_app/features/transaction/domain/entities/transaction_entity.dart';
import 'package:penyintas_app/features/transaction/domain/usecases/update_transaction_usecase.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/transaction_list_bloc.dart';
import 'package:penyintas_app/features/transaction/presentation/widgets/edit_transaction_sheet.dart';
import 'package:penyintas_app/features/transaction/presentation/bloc/edit_transaction_bloc.dart';

import '../split_test_fixtures.dart';
import 'split_test_app.dart';

class _Bloc extends MockBloc<SplitDetailEvent, SplitDetailState>
    implements SplitDetailBloc {}

class _Undo extends Mock implements UndoDeleteSplit {}

class _Update extends Mock implements UpdateTransactionUseCase {}

class _FakeSnap extends Fake implements DeletedSplitSnapshot {}

class _Analytics extends Mock implements AnalyticsService {}

SplitRecord _rata() {
  final m =
      splitRata(); // Warung · 24 Sep 2026 · 90.000 · Aku (Devano) bayar, Raka, Sinta — 30.000 masing-masing
  return SplitRecord(
    header: m.toHeader(isRecorded: false),
    payload: (m.decodePayload() as SplitDecodeOk).payload,
  );
}

/// N2 — Aku membayar 90.000 tetapi TIDAK ikut menanggung.
SplitRecord _menalangi() => SplitRecord(
  header: SplitHeader(
    id: 's1',
    title: 'Galon',
    dayKey: 20260924,
    mode: SplitMode.equal,
    total: 90000,
    myShare: 0,
    paidByMe: true,
    payloadState: SplitPayloadState.ok,
    isRecorded: false,
    createdAt: DateTime(2026, 9, 24),
    updatedAt: DateTime(2026, 9, 24),
  ),
  payload: const SplitPayload(
    draft: SplitDraft(
      mode: SplitMode.equal,
      participants: [
        SplitParticipant(id: 'p1', name: '', isMe: true, sharing: false),
        SplitParticipant(id: 'p2', name: 'Raka', isMe: false, sharing: true),
        SplitParticipant(id: 'p3', name: 'Sinta', isMe: false, sharing: true),
      ],
      payerId: 'p1',
      equalTotal: 90000,
    ),
    result: SplitSnapshot(
      cv: 1,
      grandTotal: 90000,
      shares: {'p2': 45000, 'p3': 45000},
      meName: 'Devano',
    ),
  ),
);

/// Per item: [n] orang (Aku pembayar + teman bernama [nama]), tiap orang satu
/// item, dua item pertama dipakai bertiga. Angka snapshot dikarang (tak dihitung).
SplitRecord _itemized({int n = 3, String Function(int)? nama}) {
  final orang = [
    const SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
    for (var i = 2; i <= n; i++)
      SplitParticipant(
        id: 'p$i',
        name: nama?.call(i) ?? 'Teman $i',
        isMe: false,
        sharing: true,
      ),
  ];
  final shares = {for (var i = 1; i <= n; i++) 'p$i': 1000000 + i * 1000};
  final total = shares.values.fold(0, (a, b) => a + b);
  return SplitRecord(
    header: SplitHeader(
      id: 's1',
      title: 'Makan',
      dayKey: 20260924,
      mode: SplitMode.itemized,
      total: total,
      myShare: shares['p1']!,
      paidByMe: true,
      payloadState: SplitPayloadState.ok,
      isRecorded: false,
      createdAt: DateTime(2026, 9, 24),
      updatedAt: DateTime(2026, 9, 24),
    ),
    payload: SplitPayload(
      draft: SplitDraft(
        mode: SplitMode.itemized,
        participants: orang,
        payerId: 'p1',
        items: [
          SplitItem(
            id: 'i1',
            name: 'ayam bakar',
            amount: 60000,
            assignees: ['p1', 'p2', if (n > 2) 'p3'],
          ),
          SplitItem(
            id: 'i2',
            name: 'es teh',
            amount: 15000,
            assignees: ['p1', 'p2'],
          ),
          for (var i = 3; i <= n; i++)
            SplitItem(
              id: 'x$i',
              name: 'menu $i',
              amount: 20000,
              assignees: ['p$i'],
            ),
        ],
      ),
      result: SplitSnapshot(
        cv: 1,
        grandTotal: total,
        shares: shares,
        meName: 'Devano',
      ),
    ),
  );
}

SplitHeader _kepala(SplitPayloadState st) => SplitHeader(
  id: 's1',
  title: 'Warung',
  dayKey: 20260924,
  mode: SplitMode.equal,
  total: 90000,
  myShare: 30000,
  paidByMe: true,
  payloadState: st,
  isRecorded: false,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
);

final _tx = TransactionEntity(
  id: 'split_s1',
  amount: 30000,
  category: 'food',
  type: TransactionType.expense,
  date: DateTime(2026, 9, 24, 12),
  isFixed: false,
  isSynced: false,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
  sourceSplitId: 's1',
);

CategoryEntity _cat(String slug, int order) => CategoryEntity(
  id: order,
  slug: slug,
  labelKey: 'category_$slug',
  isBuiltIn: true,
  isLimitable: true,
  type: 'expense',
  sortOrder: order,
);

final _snap = DeletedSplitSnapshot(
  split: SplitRowData(
    id: 's1',
    title: 'Warung',
    dayKey: 20260924,
    mode: SplitMode.equal,
    total: 90000,
    myShare: 30000,
    paidByMe: true,
    payloadJson: '{}',
    payloadState: SplitPayloadState.ok,
    createdAt: DateTime(2026, 9, 24),
    updatedAt: DateTime(2026, 9, 24),
  ),
  transaction: null,
  token: const SessionToken('u1', 0),
);

void main() {
  late AppLocalizations l10n;
  late _Bloc bloc;
  late _Undo undo;
  late GoRouter router;
  final sl = GetIt.instance;

  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
    registerFallbackValue(_FakeSnap());
  });

  setUp(() {
    bloc = _Bloc();
    undo = _Undo();
    when(() => undo(any())).thenAnswer((_) async => const Right(unit));
    sl
      ..registerFactory<UndoDeleteSplit>(() => undo)
      ..registerFactory<UpdateTransactionUseCase>(_Update.new);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform,
          (_) async => null,
        ); // Clipboard (Task 27/31)
  });
  tearDown(sl.reset);

  SplitDetailState muat(SplitRecord r, {TransactionEntity? tx}) =>
      SplitDetailState(
        status: SplitDetailStatus.loaded,
        record: r,
        header: r.header,
        linkedTx: tx,
        expenseCategories: [_cat('food', 0), _cat('transport', 1)],
        defaultCategory: 'food',
      );

  Future<void> pasang(
    WidgetTester tester,
    SplitDetailState s, {
    Stream<SplitDetailState>? transisi,
    bool dark = false,
    bool dariRiwayat = false, // halaman di-push → tombol kembali AppBar ada
  }) async {
    if (transisi != null) {
      whenListen(bloc, transisi, initialState: s);
    } else {
      when(() => bloc.state).thenReturn(s);
    }
    router = GoRouter(
      initialLocation: dariRiwayat ? '/split' : '/split/s1',
      routes: [
        GoRoute(
          path: '/split',
          builder: (_, _) => const Scaffold(body: Text('RIWAYAT')),
          routes: [
            GoRoute(
              path: ':id/edit',
              builder: (_, _) => const Scaffold(body: Text('EDIT')),
            ),
            GoRoute(
              path: ':id',
              builder: (_, st) => BlocProvider<SplitDetailBloc>.value(
                value: bloc,
                child: SplitDetailPage(splitId: st.pathParameters['id']!),
              ),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      splitTestRouterApp(l10n: l10n, router: router, dark: dark),
    );
    await tester.pumpAndSettle();
    if (dariRiwayat) {
      unawaited(router.push('/split/s1'));
      await tester.pumpAndSettle();
    }
  }

  Future<void> bukaMenu(WidgetTester tester) async {
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'T23.1 · hero bagianmu numericLg + rincian struk (pembayar terakhir, "(yang bayar)")',
    (tester) async {
      await pasang(tester, muat(_rata()));
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              w.data == 'Rp 30.000' &&
              w.style?.fontSize == AppTextStyles.numericLg.fontSize,
        ),
        findsOneWidget,
      );
      final y = [
        for (final n in ['Raka', 'Sinta', 'Devano'])
          tester.getTopLeft(find.text(n)).dy,
      ];
      expect(
        y[0] < y[1] && y[1] < y[2],
        isTrue,
        reason: 'non-pembayar urut input, pembayar terakhir',
      );
      expect(find.text(l10n.splitSharePaidTag), findsOneWidget);
    },
  );

  testWidgets(
    'T23.2 · paidByMe → catatan talangan Rp 60.000 (total − bagianmu)',
    (tester) async {
      await pasang(tester, muat(_rata()));
      expect(find.text(l10n.splitPaidByMeNote('Rp 60.000')), findsOneWidget);
    },
  );

  testWidgets(
    'T23.3 · N2: Aku menalangi → "Kamu menalangi Rp 90.000"; tombol Catat tersembunyi',
    (tester) async {
      await pasang(tester, muat(_menalangi()));
      expect(find.text(l10n.splitYouCovered('Rp 90.000')), findsOneWidget);
      expect(find.text(l10n.splitRecordMyShare), findsNothing);
    },
  );

  testWidgets(
    'T23.4 · N3/P1: baris Tercatat → EditTransactionSheet terbuka TANPA TransactionListBloc di tree',
    (tester) async {
      // EditTransactionSheet (P5, bukan kode task ini) butuh tinggi > 600 dp bawaan test.
      layarSempit(tester, lebar: 400, tinggi: 1000);
      await pasang(tester, muat(_rata(), tx: _tx));
      expect(find.text(l10n.splitRecordMyShare), findsNothing);
      await tester.tap(find.text(l10n.splitRecordedRow(l10n.categoryFood)));
      await tester.pumpAndSettle();
      expect(find.byType(EditTransactionSheet), findsOneWidget);
      expect(find.byType(BlocProvider<TransactionListBloc>), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'T24.13 · baris Tercatat → sheet edit TERKUNCI berjudul split (txSplitLockedNote)',
    (tester) async {
      layarSempit(tester, lebar: 400, tinggi: 1000);
      await pasang(tester, muat(_rata(), tx: _tx));
      await tester.tap(find.text(l10n.splitRecordedRow(l10n.categoryFood)));
      await tester.pumpAndSettle();
      expect(find.byType(EditTransactionSheet), findsOneWidget);
      expect(find.text(l10n.txSplitLockedNote('Warung')), findsOneWidget);
      expect(find.text(l10n.txDoneBtn), findsNothing); // numpad tak terbuka
      // #302 — nominal terkunci juga di bloc, bukan cuma di UI.
      final b = tester
          .element(find.byType(EditTransactionSheet))
          .read<EditTransactionBloc>();
      b.add(const EditAmountChanged(1));
      await tester.pump();
      expect((b.state as EditTransactionInProgress).amount, _tx.amount);
    },
  );

  testWidgets(
    'T23.5 · Catat bagianku → sheet → SplitRecordRequested(kategori pilihan)',
    (tester) async {
      await pasang(tester, muat(_rata()));
      await tester.tap(find.text(l10n.splitRecordMyShare));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.categoryTransport));
      await tester.pump();
      await tester.tap(find.text(l10n.splitRecordSave));
      await tester.pumpAndSettle();
      verify(() => bloc.add(const SplitRecordRequested('transport'))).called(1);
    },
  );

  for (final (st, pesan) in [
    (SplitPayloadState.newerVersion, 'newer'),
    (SplitPayloadState.corrupt, 'corrupt'),
  ]) {
    testWidgets(
      'T23.6 · S-D5 ($pesan): pesan tak-bisa-dibuka; Ubah & Catat nonaktif; Hapus aktif',
      (tester) async {
        await pasang(
          tester,
          SplitDetailState(
            status: SplitDetailStatus.unopenable,
            header: _kepala(st),
          ),
        );
        expect(
          find.text(
            st == SplitPayloadState.newerVersion
                ? l10n.splitUnopenableNewer
                : l10n.splitUnopenableCorrupt,
          ),
          findsOneWidget,
        );
        expect(
          find.text(l10n.splitRecordMyShare),
          findsNothing,
        ); // Catat nonaktif (§4.4)
        await bukaMenu(tester);
        PopupMenuItem<String> item(String label) =>
            tester.widget<PopupMenuItem<String>>(
              find.widgetWithText(PopupMenuItem<String>, label),
            );
        expect(item(l10n.splitMenuEdit).enabled, isFalse);
        expect(item(l10n.splitMenuDelete).enabled, isTrue);
      },
    );
  }

  Future<void> hapusSendiri(WidgetTester tester) => pasang(
    tester,
    muat(_rata()),
    transisi: Stream.fromIterable([
      muat(_rata()).copyWith(status: SplitDetailStatus.deleting),
      muat(_rata()).copyWith(status: SplitDetailStatus.deleted, deleted: _snap),
      muat(_rata()).copyWith(
        status: SplitDetailStatus.missing,
        deleted: _snap,
      ), // stream Drift menyusul
    ]),
  );

  testWidgets(
    'T23.7 · P4: deleting → deleted (→ missing susulan) = SATU navigasi + SATU SnackBar "Split dihapus"',
    (tester) async {
      await hapusSendiri(tester);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/split');
      expect(find.text('RIWAYAT'), findsOneWidget);
      expect(find.text(l10n.splitDeleted), findsOneWidget);
      expect(find.text(l10n.splitNotFound), findsNothing);
    },
  );

  testWidgets(
    'T23.8 · Urungkan bekerja SETELAH halaman di-dispose → UndoDeleteSplit(snapshot)',
    (tester) async {
      await hapusSendiri(tester);
      expect(find.byType(SplitDetailPage), findsNothing); // sudah di-dispose
      await tester.tap(find.text(l10n.splitUndo));
      await tester.pump();
      verify(() => undo(_snap)).called(1);
    },
  );

  testWidgets('T23.9 · SnackBar hapus: persist false + tombol Urungkan', (
    tester,
  ) async {
    await hapusSendiri(tester);
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.persist, isFalse);
    expect(bar.action?.label, l10n.splitUndo);
  });

  testWidgets(
    'T23.10 · E13: missing → /split + "Split ini sudah dihapus." sekali',
    (tester) async {
      await pasang(
        tester,
        const SplitDetailState(),
        transisi: Stream.fromIterable([
          const SplitDetailState(status: SplitDetailStatus.missing),
          const SplitDetailState(
            status: SplitDetailStatus.missing,
            defaultCategory: 'food',
          ), // emisi ulang (beda field netral)
        ]),
      );
      expect(find.text('RIWAYAT'), findsOneWidget);
      expect(find.text(l10n.splitNotFound), findsOneWidget);
    },
  );

  testWidgets(
    'T23.13 · V2: split TAK BISA DIBUKA — dialog menyebut permanen; SnackBar hapus TANPA Urungkan',
    (tester) async {
      final awal = SplitDetailState(
        status: SplitDetailStatus.unopenable,
        header: _kepala(SplitPayloadState.newerVersion),
      );
      await pasang(tester, awal);
      await bukaMenu(tester);
      await tester.tap(find.text(l10n.splitMenuDelete));
      await tester.pumpAndSettle();
      expect(find.text(l10n.splitDeletePermanent), findsOneWidget);
      await tester.tap(find.text(l10n.btnCancel));
      await tester.pumpAndSettle();
      final snapRusak = DeletedSplitSnapshot(
        split: SplitRowData(
          id: 's1',
          title: 'Warung',
          dayKey: 20260924,
          mode: SplitMode.equal,
          total: 90000,
          myShare: 30000,
          paidByMe: true,
          payloadJson: '{"v":2}',
          payloadState: SplitPayloadState.newerVersion,
          createdAt: DateTime(2026, 9, 24),
          updatedAt: DateTime(2026, 9, 24),
        ),
        transaction: null,
        token: const SessionToken('u1', 0),
      );
      await pasang(
        tester,
        awal,
        transisi: Stream.fromIterable([
          awal.copyWith(status: SplitDetailStatus.deleting),
          awal.copyWith(status: SplitDetailStatus.deleted, deleted: snapRusak),
        ]),
      );
      expect(find.text(l10n.splitDeleted), findsOneWidget);
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).action, isNull);
    },
  );

  testWidgets(
    'T23.14 · V13: Urungkan gagal → SnackBar "Split belum bisa dipulihkan."',
    (tester) async {
      when(
        () => undo(any()),
      ).thenAnswer((_) async => const Left(CacheFailure()));
      await hapusSendiri(tester);
      await tester.tap(find.text(l10n.splitUndo));
      await tester.pumpAndSettle();
      expect(find.text(l10n.splitUndoFailed), findsOneWidget);
    },
  );

  testWidgets(
    'T23.12 · E17: hapus split tercatat → kotak "hapus juga" default TIDAK; dicentang → alsoDeleteTx true',
    (tester) async {
      await pasang(tester, muat(_rata(), tx: _tx));
      Future<void> hapus({required bool centang}) async {
        await bukaMenu(tester);
        await tester.tap(find.text(l10n.splitMenuDelete));
        await tester.pumpAndSettle();
        final kotak = tester.widget<CheckboxListTile>(
          find.byType(CheckboxListTile),
        );
        expect(kotak.value, isFalse);
        expect(
          find.text(l10n.splitDeleteAlsoRecord('Rp 30.000')),
          findsOneWidget,
        );
        if (centang) {
          await tester.tap(find.byType(CheckboxListTile));
          await tester.pump();
        }
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(l10n.splitMenuDelete),
          ),
        );
        await tester.pumpAndSettle();
      }

      await hapus(centang: false);
      verify(
        () => bloc.add(const SplitDeleteRequested(alsoDeleteTx: false)),
      ).called(1);
      await hapus(centang: true);
      verify(
        () => bloc.add(const SplitDeleteRequested(alsoDeleteTx: true)),
      ).called(1);
    },
  );

  testWidgets(
    'T23.16 · galat muat: hanya pesan; tanpa spinner, menu, tombol Catat, SnackBar; tombol kembali ada',
    (tester) async {
      await pasang(
        tester,
        const SplitDetailState(status: SplitDetailStatus.loadFailed),
        dariRiwayat: true,
      );
      expect(find.text(l10n.splitLoadFailed), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(find.text(l10n.splitRecordMyShare), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);
      expect(
        find.text(l10n.splitUnopenableCorrupt),
        findsNothing,
      ); // sengaja beda dari split rusak
    },
  );

  testWidgets(
    'T23.17 · kontras: teks struk & pesan ≥ 4,5:1 di kedua tema; garis putus ≥ 3:1 di cardDark',
    (tester) async {
      Color warna(Finder f) =>
          ((tester.renderObject<RenderParagraph>(f)).text as TextSpan)
              .style!
              .color!;
      for (final dark in [false, true]) {
        final card = dark ? AppColors.cardDark : AppColors.cardLight;
        final bg = dark ? AppColors.bgDark : AppColors.bgLight;
        // ganti tema di tree yang sama lalu settle
        await pasang(tester, muat(_itemized()), dark: dark);
        await tester.pumpAndSettle();
        final teksStruk = find.descendant(
          of: find.byType(SplitReceiptView),
          matching: find.byType(Text),
        );
        expect(teksStruk, findsWidgets);
        for (var i = 0; i < teksStruk.evaluate().length; i++) {
          final t = teksStruk.at(i);
          expect(
            rasioKontras(warna(t), card),
            greaterThanOrEqualTo(4.5),
            reason: 'struk[$i] dark=$dark',
          );
        }
        expect(find.textContaining('ayam bakar'), findsWidgets);
        for (final f in [
          find.text(l10n.splitYourShare),
          find.text(
            l10n.splitPaidByMeNote(
              formatRupiah(
                _itemized().header.total - _itemized().header.myShare,
              ),
            ),
          ),
        ]) {
          expect(
            rasioKontras(warna(f), bg),
            greaterThanOrEqualTo(4.5),
            reason: 'hero/catatan dark=$dark',
          );
        }
        final garis = tester
            .widget<SplitDashedDivider>(find.byType(SplitDashedDivider))
            .color;
        expect(
          rasioKontras(garis, card),
          greaterThanOrEqualTo(3.0),
          reason: 'garis putus dark=$dark',
        );
        for (final st in [
          SplitDetailStatus.loadFailed,
          SplitDetailStatus.unopenable,
        ]) {
          await pasang(
            tester,
            SplitDetailState(
              status: st,
              header: st == SplitDetailStatus.unopenable
                  ? _kepala(SplitPayloadState.corrupt)
                  : null,
            ),
            dark: dark,
          );
          final pesan = find.text(
            st == SplitDetailStatus.loadFailed
                ? l10n.splitLoadFailed
                : l10n.splitUnopenableCorrupt,
          );
          expect(
            rasioKontras(warna(pesan), bg),
            greaterThanOrEqualTo(4.5),
            reason: '$st dark=$dark',
          );
        }
      }
    },
  );

  testWidgets(
    'T23.18 · 320x568, skala teks 2,0, 20 orang bernama 30 karakter, Per item → tanpa overflow, nominal utuh',
    (tester) async {
      layarSempit(tester, lebar: 320, tinggi: 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final rek = _itemized(
        n: 20,
        nama: (i) =>
            'Nama Panjang Sekali Nomor ${i.toString().padLeft(2, '0')} X',
      );
      expect(rek.payload.draft.participants[1].name.length, 30);
      await pasang(tester, muat(rek));
      expect(tester.takeException(), isNull);
      for (final nominal in rek.payload.result.shares.values) {
        // Hero (bagianmu) memuat nominal yang sama → batasi ke struk.
        final f = find.descendant(
          of: find.byType(SplitReceiptView),
          matching: find.text(formatRupiah(nominal)),
        );
        expect(f, findsOneWidget, reason: formatRupiah(nominal));
        final r = tester.getRect(f);
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(320));
        final rp = tester.renderObject<RenderParagraph>(f);
        expect(rp.didExceedMaxLines, isFalse);
      }
    },
  );

  testWidgets('T27.5 · tombol Bagikan tampil saat loaded → membuka sheet', (
    tester,
  ) async {
    await pasang(tester, muat(_rata()));
    await tester.tap(find.byTooltip(l10n.splitShare));
    await tester.pumpAndSettle();
    expect(find.text(l10n.splitShareSendText), findsOneWidget);
    expect(find.text(l10n.splitShareCopy), findsOneWidget);
  });

  testWidgets('T27.6 · S-D5: tak bisa dibuka → tombol Bagikan TIDAK ada', (
    tester,
  ) async {
    await pasang(
      tester,
      SplitDetailState(
        status: SplitDetailStatus.unopenable,
        header: _kepala(SplitPayloadState.corrupt),
      ),
    );
    expect(find.byTooltip(l10n.splitShare), findsNothing);
  });

  testWidgets('T27.6b · galat muat → tombol Bagikan TIDAK ada', (tester) async {
    await pasang(
      tester,
      const SplitDetailState(status: SplitDetailStatus.loadFailed),
    );
    expect(find.byTooltip(l10n.splitShare), findsNothing);
  });

  testWidgets(
    'T31.7 · Salin dari sheet Bagikan di detail → logSplitShared(format: "copy")',
    (tester) async {
      final an = _Analytics();
      when(
        () => an.logSplitShared(format: any(named: 'format')),
      ).thenAnswer((_) async {});
      sl.registerSingleton<AnalyticsService>(an);
      await pasang(tester, muat(_rata()));
      await tester.tap(find.byTooltip(l10n.splitShare));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.splitShareCopy));
      await tester.pumpAndSettle();
      verify(() => an.logSplitShared(format: 'copy')).called(1);
    },
  );

  testWidgets(
    'T31.10c · logSplitShared melempar Future galat → tak ada galat lolos ke zona',
    (tester) async {
      final an = _Analytics();
      when(
        () => an.logSplitShared(format: any(named: 'format')),
      ).thenAnswer((_) => Future.error(StateError('analytics')));
      sl.registerSingleton<AnalyticsService>(an);
      await pasang(tester, muat(_rata()));
      final galat = <Object>[];
      await runZonedGuarded(() async {
        await tester.tap(find.byTooltip(l10n.splitShare));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.splitShareCopy));
        await tester.pumpAndSettle();
      }, (e, _) => galat.add(e));
      expect(galat, isEmpty);
      verify(() => an.logSplitShared(format: 'copy')).called(1);
    },
  );

  testWidgets('U2 · nominal tiap orang rata kanan di tepi isi struk', (
    tester,
  ) async {
    await pasang(tester, muat(_itemized()));
    final struk = tester.getRect(find.byType(SplitReceiptView));
    for (final nominal in ['Rp 1.001.000', 'Rp 1.002.000', 'Rp 1.003.000']) {
      final f = find.descendant(
        of: find.byType(SplitReceiptView),
        matching: find.text(nominal),
      );
      expect(
        tester.getTopRight(f).dx,
        moreOrLessEquals(struk.right - AppSpacing.lg, epsilon: 0.5),
        reason: nominal,
      );
    }
  });

  testWidgets('U8 · detail menampilkan tanggal split', (tester) async {
    await pasang(tester, muat(_rata()));
    expect(find.text('Kamis, 24 Sep 2026'), findsOneWidget);
  });

  testWidgets('U6 · sheet Catat dari detail memuat nominal bagianku', (
    tester,
  ) async {
    await pasang(tester, muat(_rata()));
    await tester.tap(find.text(l10n.splitRecordMyShare));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(SplitRecordSheet),
        matching: find.text('Rp 30.000'),
      ),
      findsOneWidget,
    );
  });
}
