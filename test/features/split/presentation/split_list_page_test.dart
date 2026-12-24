import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/theme/app_spacing.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_monthly_summary.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';
import 'package:penyintas_app/features/split/presentation/pages/split_list_page.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_history_row.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_month_header.dart';

import 'split_test_app.dart';

class _MockBloc extends MockBloc<SplitListEvent, SplitListState>
    implements SplitListBloc {}

SplitHeader _h({
  String id = '6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b',
  String title = '',
  int myShare = 30000,
  bool recorded = false,
  SplitPayloadState state = SplitPayloadState.ok,
}) => SplitHeader(
  id: id,
  title: title,
  dayKey: 20260924,
  mode: SplitMode.equal,
  total: 90000,
  myShare: myShare,
  paidByMe: true,
  payloadState: state,
  isRecorded: recorded,
  createdAt: DateTime(2026, 9, 24),
  updatedAt: DateTime(2026, 9, 24),
);

void main() {
  late AppLocalizations l10n;
  late _MockBloc bloc;

  setUpAll(() async {
    initializeDateFormatting();
    l10n = await muatL10n();
  });
  setUp(() => bloc = _MockBloc());

  SplitListState loaded(List<SplitHeader> h) => SplitListState(
    status: SplitListStatus.loaded,
    months: groupSplitsByMonth(h),
  );

  GoRouter router() => GoRouter(
    initialLocation: '/split',
    routes: [
      GoRoute(
        path: '/split',
        builder: (_, _) => BlocProvider<SplitListBloc>.value(
          value: bloc,
          child: const SplitListPage(),
        ),
        routes: [
          GoRoute(path: 'new', builder: (_, _) => const Text('EDITOR')),
          GoRoute(
            path: ':id',
            builder: (_, s) => Text('DETAIL ${s.pathParameters['id']}'),
          ),
        ],
      ),
    ],
  );

  testWidgets('T17.4 · kosong → copy hangat + CTA; tap CTA → /split/new', (
    tester,
  ) async {
    when(() => bloc.state).thenReturn(
      const SplitListState(
        status: SplitListStatus.loaded,
        restore: SplitRestoreStatus.selesai,
      ),
    );
    await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
    expect(find.text(l10n.splitEmptyBody), findsOneWidget);
    await tester.tap(find.text(l10n.splitEmptyCta));
    await tester.pumpAndSettle();
    expect(find.text('EDITOR'), findsOneWidget);
  });

  testWidgets('W1 · #315: kosong + memuat → spinner, BUKAN "belum ada"', (
    tester,
  ) async {
    when(
      () => bloc.state,
    ).thenReturn(const SplitListState(status: SplitListStatus.loaded));
    await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(l10n.splitRestoreLoading), findsOneWidget);
    expect(find.text(l10n.splitEmptyBody), findsNothing);
  });

  testWidgets('W2 · #315: kosong + gagal → pesan + "Coba lagi"', (
    tester,
  ) async {
    when(() => bloc.state).thenReturn(
      const SplitListState(
        status: SplitListStatus.loaded,
        restore: SplitRestoreStatus.gagal,
      ),
    );
    await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
    expect(find.text(l10n.splitRestoreFailed), findsOneWidget);
    expect(find.text(l10n.splitEmptyBody), findsNothing);
    await tester.tap(find.text(l10n.splitRestoreRetry));
    verify(() => bloc.add(const SplitRestoreRequested())).called(1);
  });

  testWidgets('W3 · #315: daftar berisi + gagal → daftar tampil tanpa pesan', (
    tester,
  ) async {
    when(() => bloc.state).thenReturn(
      SplitListState(
        status: SplitListStatus.loaded,
        months: groupSplitsByMonth([_h()]),
        restore: SplitRestoreStatus.gagal,
      ),
    );
    await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
    expect(find.byType(SplitHistoryRow), findsOneWidget);
    expect(find.text(l10n.splitRestoreFailed), findsNothing);
  });

  testWidgets(
    'T17.5 · baris: judul default, bagianmu, badge per status (R1, S-D3, S-D5)',
    (tester) async {
      when(() => bloc.state).thenReturn(
        loaded([
          _h(id: '1', title: ''),
          _h(id: '2', title: 'Galon', recorded: true),
          _h(id: '3', title: 'Lama', state: SplitPayloadState.newerVersion),
          _h(id: '4', title: 'Rusak', state: SplitPayloadState.corrupt),
          _h(id: '5', title: 'Traktir', myShare: 0),
        ]),
      );
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      expect(find.text('Patungan 24 Sep'), findsOneWidget);
      expect(find.text(l10n.splitRowShare('Rp 30.000')), findsNWidgets(4));
      expect(
        find.text(l10n.splitBadgeUnrecorded.toUpperCase()),
        findsOneWidget,
      );
      expect(find.text(l10n.splitBadgeRecorded.toUpperCase()), findsOneWidget);
      expect(find.text(l10n.splitBadgeNewer.toUpperCase()), findsOneWidget);
      expect(find.text(l10n.splitBadgeCorrupt.toUpperCase()), findsOneWidget);
      expect(
        find.text('SEPTEMBER 2026'),
        findsOneWidget,
      ); // header section bulan
    },
  );

  testWidgets(
    'T17.6 · Review Focus #3: 320dp, judul 60 karakter, nominal 10⁹ → tanpa overflow',
    (tester) async {
      layarSempit(tester);
      when(
        () => bloc.state,
      ).thenReturn(loaded([_h(title: 'W' * 60, myShare: 1000000000)]));
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      expect(tester.takeException(), isNull);
      // Font uji (Ahem) tak membuat teks panjang overflow → buktikan ellipsis aktif.
      expect(
        tester
            .renderObject<RenderParagraph>(find.text('W' * 60))
            .didExceedMaxLines,
        isTrue,
      );
    },
  );

  testWidgets('T17.7 · dark mode: latar bgDark', (tester) async {
    when(() => bloc.state).thenReturn(loaded([_h()]));
    await tester.pumpWidget(
      splitTestRouterApp(l10n: l10n, router: router(), dark: true),
    );
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor, AppColors.bgDark);
  });

  testWidgets('T17.8 · tap baris → /split/{id}', (tester) async {
    when(() => bloc.state).thenReturn(loaded([_h(id: 'abc')]));
    await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
    await tester.tap(find.text('Patungan 24 Sep'));
    await tester.pumpAndSettle();
    expect(find.text('DETAIL abc'), findsOneWidget);
  });

  testWidgets(
    'T17.11 · V12: layar galat memakai splitListLoadFailed (bukan "belum tersimpan")',
    (tester) async {
      when(() => bloc.state).thenReturn(
        const SplitListState(
          status: SplitListStatus.failure,
          failure: CacheFailure(),
        ),
      );
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      expect(find.text(l10n.splitListLoadFailed), findsOneWidget);
      expect(find.text(l10n.splitSaveFailed), findsNothing);
    },
  );

  testWidgets(
    'T17.12 · V8: teks badge ≥ 4,5:1 terhadap latarnya, terang & gelap, semua status',
    (tester) async {
      for (final dark in [false, true]) {
        when(() => bloc.state).thenReturn(
          loaded([
            _h(id: '1'),
            _h(id: '2', recorded: true),
            _h(id: '3', state: SplitPayloadState.newerVersion),
            _h(id: '4', state: SplitPayloadState.corrupt),
          ]),
        );
        await tester.pumpWidget(
          splitTestRouterApp(l10n: l10n, router: router(), dark: dark),
        );
        // Ganti tema dianimasikan (AnimatedTheme) — tunggu selesai sebelum membaca warna.
        await tester.pumpAndSettle();
        final latar = dark ? AppColors.surfaceDark : AppColors.surfaceLight;
        for (final teks in [
          l10n.splitBadgeUnrecorded,
          l10n.splitBadgeRecorded,
          l10n.splitBadgeNewer,
          l10n.splitBadgeCorrupt,
        ]) {
          final w = tester.widget<Text>(find.text(teks.toUpperCase()));
          expect(
            rasioKontras(w.style!.color!, latar),
            greaterThanOrEqualTo(4.5),
            reason: '$teks dark=$dark',
          );
        }
      }
    },
  );

  testWidgets(
    'T17.13 · koreksi desain: skala teks 2,0 di 320dp → baris & header bulan tanpa overflow',
    (tester) async {
      layarSempit(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final h = [
        _h(id: 'a', title: 'W' * 60, myShare: 1000000000),
        SplitHeader(
          id: 'b',
          title: 'Galon',
          dayKey: 20260810,
          mode: SplitMode.equal,
          total: 90000,
          myShare: 30000,
          paidByMe: true,
          payloadState: SplitPayloadState.ok,
          isRecorded: true,
          createdAt: DateTime(2026, 8, 10),
          updatedAt: DateTime(2026, 8, 10),
        ),
      ];
      when(() => bloc.state).thenReturn(loaded(h));
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      expect(tester.takeException(), isNull);
      // Tinggi header memuat teks yang membesar + 2×sm (tidak terpotong 40dp tetap).
      final headers = find.byType(SplitMonthHeader);
      expect(headers, findsWidgets);
      for (var i = 0; i < tester.widgetList(headers).length; i++) {
        final tinggiHeader = tester.getSize(headers.at(i)).height;
        final tinggiTeks = tester
            .getSize(
              find.descendant(of: headers.at(i), matching: find.byType(Text)),
            )
            .height;
        expect(
          tinggiHeader,
          greaterThanOrEqualTo(tinggiTeks + 16),
          reason: 'header #$i',
        );
      }
    },
  );

  testWidgets(
    'T17.14 · koreksi desain: setelah digulir habis, baris terakhir tak tertutup FAB',
    (tester) async {
      layarSempit(tester);
      // Inset navigasi sistem 48dp (3 px/dp) di bawah layar.
      tester.view.padding = const FakeViewPadding(bottom: 144);
      tester.view.viewPadding = const FakeViewPadding(bottom: 144);
      final semua = [
        for (var i = 0; i < 14; i++) _h(id: 'id$i', title: 'Baris $i'),
      ];
      when(() => bloc.state).thenReturn(loaded(semua));
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -20000));
      await tester.pumpAndSettle();
      final kartuTerakhir = find.descendant(
        of: find.byType(SplitHistoryRow).last,
        matching: find.byType(InkWell),
      );
      final bawahKartu = tester.getBottomLeft(kartuTerakhir).dy;
      final atasFab = tester.getTopLeft(find.byType(FloatingActionButton)).dy;
      // Ada jarak napas (≥ sm), bukan sekadar bersinggungan dengan FAB.
      expect(atasFab - bawahKartu, greaterThanOrEqualTo(AppSpacing.sm));
    },
  );

  test(
    'T17.9 · tile dashboard membuka /split (bukan "segera hadir"); router memasang buildSplitRoute',
    () {
      final dash = File(
        'lib/features/dashboard/presentation/pages/dashboard_page.dart',
      ).readAsStringSync();
      final i = dash.indexOf('l10n.dashboardBentoSplitLabel');
      expect(dash.substring(i, i + 200), contains("context.push('/split')"));
      final r = File('lib/core/routing/app_router.dart').readAsStringSync();
      expect(r, contains('buildSplitRoute(),'));
    },
  );

  const penuh = SplitMonthlySummary(
    monthKey: 202609,
    count: 20,
    myShareSum: 1000000000,
    coveredSum: 1000000000,
    unrecordedSum: 1000000000,
  );

  testWidgets(
    'T30.5 · U3 segmen (Rp + angka tak terpisah baris): "1 patungan · kamu talangi Rp 20.000"; bagianmu & belum dicatat 0 → disembunyikan',
    (tester) async {
      when(() => bloc.state).thenReturn(
        loaded([_h(myShare: 0)]).copyWith(
          summaries: {
            202609: const SplitMonthlySummary(
              monthKey: 202609,
              count: 1,
              myShareSum: 0,
              coveredSum: 20000,
              unrecordedSum: 0,
            ),
          },
        ),
      );
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      await tester.pumpAndSettle();
      expect(
        find.text(
          '${l10n.splitMonthCount(1)} · ${l10n.splitMonthCovered('Rp\u00A020.000')}',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(l10n.splitMonthYourShare('Rp\u00A00')),
        findsNothing,
      );
      expect(
        find.textContaining(l10n.splitMonthUnrecorded('Rp\u00A00')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'T30.6 · semua segmen terisi (nominal 10⁹) di 320dp → tanpa overflow, maks 2 baris',
    (tester) async {
      layarSempit(tester);
      when(
        () => bloc.state,
      ).thenReturn(loaded([_h()]).copyWith(summaries: {202609: penuh}));
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final segmen = tester.widget<Text>(
        find.textContaining(l10n.splitMonthCount(20)),
      );
      expect([segmen.maxLines, segmen.overflow], [2, TextOverflow.ellipsis]);
    },
  );

  testWidgets(
    'T30.7 · bulan tanpa ringkasan (stream belum emit) → hanya nama bulan, tanpa crash',
    (tester) async {
      when(() => bloc.state).thenReturn(loaded([_h()]));
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      await tester.pumpAndSettle();
      expect(find.text('SEPTEMBER 2026'), findsOneWidget);
      expect(find.textContaining(l10n.splitMonthCount(1)), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'T30.8 · 320×568, skala teks 2,0, semua segmen terisi 10⁹ → tanpa overflow, dua baris segmen tak terpotong vertikal',
    (tester) async {
      layarSempit(tester, tinggi: 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      when(
        () => bloc.state,
      ).thenReturn(loaded([_h()]).copyWith(summaries: {202609: penuh}));
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final teks = find.textContaining(l10n.splitMonthCount(20));
      final p = tester.renderObject<RenderParagraph>(teks);
      // Font uji (Ahem) selebar tinggi: pastikan benar-benar 2 baris terpakai.
      expect(p.didExceedMaxLines, isTrue);
      final header = find.byType(SplitMonthHeader);
      final tinggiHeader = tester.getSize(header).height;
      final tinggiBaris1 = tester.getSize(find.text('SEPTEMBER 2026')).height;
      final tinggiSegmen = tester.getSize(teks).height;
      // Header memuat baris bulan + segmen penuh (2 baris) + padding vertikal 2×sm.
      expect(
        tinggiHeader,
        greaterThanOrEqualTo(tinggiBaris1 + tinggiSegmen + 2 * AppSpacing.sm),
      );
      // Dan kotak segmen masuk seluruhnya di dalam header.
      final atasH = tester.getTopLeft(header).dy;
      final bawahH = tester.getBottomLeft(header).dy;
      expect(tester.getTopLeft(teks).dy, greaterThanOrEqualTo(atasH));
      expect(tester.getBottomLeft(teks).dy, lessThanOrEqualTo(bawahH));
    },
  );

  testWidgets(
    'T30.10 · summary berubah tanpa group berubah → teks header ikut berubah (shouldRebuild)',
    (tester) async {
      final lama = SplitMonthGroup(monthKey: 202609, items: [_h()]);
      Widget pasang(SplitMonthlySummary s) => splitTestApp(
        l10n: l10n,
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: SplitMonthHeaderDelegate(
                  group: lama,
                  summary: s,
                  extent: 80,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpWidget(
        pasang(
          const SplitMonthlySummary(
            monthKey: 202609,
            count: 1,
            myShareSum: 0,
            coveredSum: 0,
            unrecordedSum: 0,
          ),
        ),
      );
      expect(find.text(l10n.splitMonthCount(1)), findsOneWidget);
      await tester.pumpWidget(
        pasang(
          const SplitMonthlySummary(
            monthKey: 202609,
            count: 2,
            myShareSum: 0,
            coveredSum: 0,
            unrecordedSum: 0,
          ),
        ),
      );
      expect(find.text(l10n.splitMonthCount(2)), findsOneWidget);
      expect(find.text(l10n.splitMonthCount(1)), findsNothing);
    },
  );
}
