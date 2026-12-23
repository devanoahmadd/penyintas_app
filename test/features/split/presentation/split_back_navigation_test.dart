import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/routing/app_router.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/usecases/undo_delete_split.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_detail_bloc.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_list_bloc.dart';

import '../split_test_fixtures.dart';
import 'split_test_app.dart';

class _List extends MockBloc<SplitListEvent, SplitListState>
    implements SplitListBloc {}

class _Detail extends MockBloc<SplitDetailEvent, SplitDetailState>
    implements SplitDetailBloc {}

class _Undo extends Mock implements UndoDeleteSplit {}

const _id = '6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b';

/// I1 — rute Bagi Tagihan sungguhan di atas `/dashboard`.
void main() {
  late AppLocalizations l10n;
  late SplitRecord record;
  late StreamController<SplitDetailState> detail;
  late int keluarAplikasi;
  final sl = GetIt.instance;

  setUpAll(() async {
    await initializeDateFormatting();
    l10n = await muatL10n();
    final m = splitRata(id: _id);
    record = SplitRecord(
      header: m.toHeader(isRecorded: false),
      payload: (m.decodePayload() as SplitDecodeOk).payload,
    );
  });

  SplitDetailState muat() => SplitDetailState(
    status: SplitDetailStatus.loaded,
    record: record,
    header: record.header,
    defaultCategory: 'food',
  );

  setUp(() {
    keluarAplikasi = 0;
    detail = StreamController<SplitDetailState>.broadcast();
    sl
      ..registerFactory<SplitListBloc>(() {
        final b = _List();
        when(() => b.state).thenReturn(
          SplitListState(
            status: SplitListStatus.loaded,
            months: groupSplitsByMonth([record.header]),
          ),
        );
        return b;
      })
      ..registerFactory<SplitDetailBloc>(() {
        final b = _Detail();
        whenListen(b, detail.stream, initialState: muat());
        return b;
      })
      ..registerFactory<UndoDeleteSplit>(_Undo.new);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (c) async {
          if (c.method == 'SystemNavigator.pop') keluarAplikasi++;
          return null;
        });
  });
  tearDown(() async {
    await detail.close();
    await sl.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> bukaRiwayat(
    WidgetTester tester, {
    String asal = '/dashboard',
  }) async {
    final router = GoRouter(
      initialLocation: asal,
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/split'),
              child: const Text('DASHBOARD'),
            ),
          ),
        ),
        GoRoute(
          path: '/asal',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/split'),
              child: const Text('ASAL'),
            ),
          ),
        ),
        buildSplitRoute(),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: router));
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    expect(find.text(l10n.splitListTitle), findsOneWidget);
  }

  Future<void> hapusDariDetail(WidgetTester tester) async {
    await tester.tap(find.text('Warung'));
    await tester.pumpAndSettle();
    detail.add(muat().copyWith(status: SplitDetailStatus.deleted));
    await tester.pumpAndSettle();
    expect(find.text(l10n.splitDeleted), findsOneWidget);
    expect(find.text(l10n.splitListTitle), findsOneWidget);
    expect(find.text('DASHBOARD', skipOffstage: false), findsNothing);
  }

  testWidgets('I1 · hapus split → Back sistem dari Riwayat → Dashboard', (
    tester,
  ) async {
    await bukaRiwayat(tester);
    await hapusDariDetail(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('DASHBOARD'), findsOneWidget);
    expect(keluarAplikasi, 0);
  });

  testWidgets('I1 · hapus split → tombol kembali AppBar → Dashboard', (
    tester,
  ) async {
    await bukaRiwayat(tester);
    await hapusDariDetail(tester);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('DASHBOARD'), findsOneWidget);
  });

  testWidgets('I1 · masuk normal → satu tombol kembali, Back = pop biasa', (
    tester,
  ) async {
    // Halaman asal BUKAN Dashboard: pop biasa kembali ke asal, sedangkan
    // `go('/dashboard')` yang salah pakai akan ketahuan.
    await bukaRiwayat(tester, asal: '/asal');
    expect(find.byType(BackButton), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('ASAL'), findsOneWidget);
    expect(find.text('DASHBOARD'), findsNothing);
    expect(keluarAplikasi, 0);
  });

  testWidgets(
    'I1 · Riwayat dibangun ulang saat detail di atasnya → Back tetap ke Dashboard',
    (tester) async {
      await bukaRiwayat(tester);
      await hapusDariDetail(tester);
      await tester.tap(find.text('Warung'));
      await tester.pumpAndSettle();
      // Skala teks/tema berubah selagi detail terbuka: Riwayat ikut dibangun.
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final riwayat = tester.element(
        find.byType(CustomScrollView, skipOffstage: false).first,
      );
      riwayat.visitAncestorElements((e) {
        e.markNeedsBuild();
        return e.widget.runtimeType.toString() != 'SplitListPage';
      });
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute(); // detail → Riwayat
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute(); // Riwayat → Dashboard
      await tester.pumpAndSettle();
      expect(find.text('DASHBOARD'), findsOneWidget);
      expect(keluarAplikasi, 0);
    },
  );
}
