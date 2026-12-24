import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/widgets/common/amount_keypad.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_colors.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/commit_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/preview_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_fees_block.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';
import 'package:penyintas_app/features/split/presentation/pages/split_editor_page.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_participant_chips.dart';
import 'package:penyintas_app/features/split/presentation/widgets/split_share_panel.dart';

import 'split_test_app.dart';

class _Defaults extends Mock implements GetSplitDefaults {}

class _Watch extends Mock implements WatchSplit {}

class _Prefs extends Mock implements PreferencesRepository {}

class _Preview extends Mock implements PreviewSaveSplit {}

class _Commit extends Mock implements CommitSaveSplit {}

class _MockEditor extends MockBloc<SplitEditorEvent, SplitEditorState>
    implements SplitEditorBloc {}

const _id = '6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b';
const _aku = SplitParticipant(id: 'p0', name: '', isMe: true, sharing: true);
const _raka = SplitParticipant(
  id: 'p1',
  name: 'Raka',
  isMe: false,
  sharing: true,
);
const _sinta = SplitParticipant(
  id: 'p2',
  name: 'Sinta',
  isMe: false,
  sharing: true,
);

/// State editor realistis: hasil dihitung kalkulator sungguhan.
SplitEditorState st({
  SplitEditorStatus status = SplitEditorStatus.editing,
  List<SplitParticipant> orang = const [_aku, _raka, _sinta],
  String payerId = 'p0',
  SplitMode mode = SplitMode.equal,
  int? equalTotal = 90000,
  List<SplitItem> items = const [],
  bool dirty = true,
  bool isEdit = false,
  int? confirmAmount,
  Failure? failure,
  bool isRecorded = false,
  int dayKey = 20260924,
  int? originalDayKey,
  int? totalOverride,
  String title = '',
  int taxBp = 0,
}) {
  final s = SplitEditorState.awal().copyWith(
    status: status,
    splitId: _id,
    isEdit: isEdit,
    mode: mode,
    participants: orang,
    payerId: payerId,
    equalTotal: equalTotal,
    items: items,
    totalOverride: totalOverride,
    title: title,
    taxBp: taxBp,
    dayKey: dayKey,
    todayKey: 20260924,
    originalDayKey: originalDayKey,
    isRecorded: isRecorded,
    dirty: dirty,
    confirmAmount: confirmAmount,
    failure: failure,
  );
  return s.copyWith(result: SplitCalculator.compute(s.draft));
}

void main() {
  late AppLocalizations l10n;
  late _MockEditor bloc;

  /// Bila diisi, halaman memakai bloc SUNGGUHAN (alur persen tak sah).
  SplitEditorBloc? nyata;

  setUpAll(() async {
    initializeDateFormatting();
    l10n = await muatL10n();
    registerFallbackValue(const SplitSaveRequested());
  });
  setUp(() {
    bloc = _MockEditor();
    nyata = null;
  });

  GoRouter router({String awal = '/split/new'}) => GoRouter(
    initialLocation: '/split',
    routes: [
      GoRoute(
        path: '/split',
        builder: (_, _) => const Scaffold(body: Text('RIWAYAT')),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, _) => BlocProvider<SplitEditorBloc>.value(
              value: nyata ?? bloc,
              child: SplitEditorPage(loadSuggestions: (_) async => const []),
            ),
          ),
          GoRoute(
            path: ':id',
            builder: (_, s) => Text('DETAIL ${s.pathParameters['id']}'),
          ),
        ],
      ),
    ],
  );

  /// [spinner]: status `saving` memutar spinner tanpa henti → `pumpAndSettle`
  /// akan kehabisan waktu; pakai pump berjangka.
  Future<void> buka(
    WidgetTester tester, {
    bool dark = false,
    bool spinner = false,
  }) async {
    final r = router();
    await tester.pumpWidget(
      splitTestRouterApp(l10n: l10n, router: r, dark: dark),
    );
    r.push('/split/new');
    if (spinner) {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    } else {
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'T21.5 · panel: Bagianmu Rp 30.000; "Lihat hasil" aktif → SplitSaveRequested',
    (tester) async {
      when(() => bloc.state).thenReturn(st());
      await buka(tester);
      expect(find.text(l10n.splitYourShare), findsOneWidget);
      expect(find.text('Rp 30.000'), findsOneWidget);
      await tester.tap(find.text(l10n.splitSeeResult));
      verify(() => bloc.add(const SplitSaveRequested())).called(1);
    },
  );

  testWidgets(
    'T21.6 · N2: Aku menalangi → "Kamu menalangi Rp 90.000"; bukan pembayar → "tidak ikut menanggung"',
    (tester) async {
      when(() => bloc.state).thenReturn(
        st(
          orang: const [
            SplitParticipant(id: 'p0', name: '', isMe: true, sharing: false),
            _raka,
            _sinta,
          ],
        ),
      );
      await buka(tester);
      expect(find.text(l10n.splitYouCovered('Rp 90.000')), findsOneWidget);
      when(() => bloc.state).thenReturn(
        st(
          orang: const [
            SplitParticipant(id: 'p0', name: '', isMe: true, sharing: false),
            _raka,
            _sinta,
          ],
          payerId: 'p1',
        ),
      );
      await buka(tester);
      expect(find.text(l10n.splitYouNotSharing), findsOneWidget);
    },
  );

  testWidgets(
    'T21.7 · tak sah: baris status + tombol nonaktif; L1 tombol cepat mengirim event',
    (tester) async {
      when(() => bloc.state).thenReturn(
        st(
          mode: SplitMode.itemized,
          equalTotal: null,
          items: const [
            SplitItem(
              id: 'i0',
              name: 'ayam',
              amount: 40000,
              assignees: ['p0', 'p1'],
            ),
          ],
        ),
      );
      await buka(tester);
      expect(
        find.textContaining(l10n.splitInvalidSharerWithoutItem('Sinta')),
        findsOneWidget,
      );
      await tester.tap(find.text(l10n.splitSeeResult));
      verifyNever(() => bloc.add(const SplitSaveRequested()));
      await tester.tap(find.text(l10n.splitActionRemoveFriend('Sinta')));
      verify(() => bloc.add(const SplitPersonRemoved('p2'))).called(1);
    },
  );

  testWidgets(
    'T21.8 · saved (baru) → pushReplacement /split/{id}; back → Riwayat; emisi ganda → SATU navigasi',
    (tester) async {
      whenListen(
        bloc,
        Stream.fromIterable([
          st(status: SplitEditorStatus.saving),
          st(status: SplitEditorStatus.saved, dirty: false),
          st(status: SplitEditorStatus.saved, dirty: false),
        ]),
        initialState: st(),
      );
      final r = router();
      await tester.pumpWidget(splitTestRouterApp(l10n: l10n, router: r));
      r.push('/split/new');
      await tester.pumpAndSettle();
      expect(find.text('DETAIL $_id'), findsOneWidget);
      r.pop();
      await tester.pumpAndSettle();
      expect(find.text('RIWAYAT'), findsOneWidget);
    },
  );

  testWidgets('T21.9 · saved (edit) → pop', (tester) async {
    whenListen(
      bloc,
      Stream.fromIterable([
        st(status: SplitEditorStatus.saved, isEdit: true, dirty: false),
      ]),
      initialState: st(isEdit: true),
    );
    await buka(tester);
    expect(find.text('RIWAYAT'), findsOneWidget);
  });

  testWidgets(
    'T21.8b · saved (edit) beruntun (saved→editing→saved sebelum frame): pop SEKALI, Riwayat tetap ada',
    (tester) async {
      whenListen(
        bloc,
        Stream.fromIterable([
          st(status: SplitEditorStatus.saved, isEdit: true, dirty: false),
          st(status: SplitEditorStatus.editing, isEdit: true, dirty: false),
          st(status: SplitEditorStatus.saved, isEdit: true, dirty: false),
        ]),
        initialState: st(isEdit: true),
      );
      await buka(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('RIWAYAT'), findsOneWidget);
    },
  );

  testWidgets(
    'T21.10 · dirty → back memunculkan "Buang split ini?"; Buang → pop',
    (tester) async {
      when(() => bloc.state).thenReturn(st());
      await buka(tester);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
      unawaited(nav.maybePop());
      await tester.pumpAndSettle();
      expect(find.text(l10n.splitDiscardTitle), findsOneWidget);
      await tester.tap(find.text(l10n.splitDiscardConfirm));
      await tester.pumpAndSettle();
      expect(find.text('RIWAYAT'), findsOneWidget);
    },
  );

  testWidgets(
    'T21.11 · Review Focus #2: back saat saving → tak ada dialog, tak ada pop',
    (tester) async {
      when(() => bloc.state).thenReturn(st(status: SplitEditorStatus.saving));
      await buka(tester, spinner: true);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
      unawaited(nav.maybePop());
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(l10n.splitDiscardTitle), findsNothing);
      expect(find.byType(SplitEditorPage), findsOneWidget);
    },
  );

  testWidgets(
    'T21.12 · Review Focus #3: 320dp, 20 peserta bernama 30 karakter → tanpa overflow',
    (tester) async {
      layarSempit(tester);
      when(() => bloc.state).thenReturn(
        st(
          orang: [
            _aku,
            for (var i = 1; i < 20; i++)
              SplitParticipant(
                id: 'p$i',
                name: 'N${i.toString().padLeft(2, '0')}${'x' * 27}',
                isMe: false,
                sharing: true,
              ),
          ],
          equalTotal: 1000000000,
        ),
      );
      await buka(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'T21.13 · E8: dialog Hapus / Batal simpan mengirim event masing-masing',
    (tester) async {
      whenListen(
        bloc,
        Stream.fromIterable([
          st(
            status: SplitEditorStatus.confirmDeleteRecord,
            confirmAmount: 30000,
          ),
        ]),
        initialState: st(),
      );
      await buka(tester);
      expect(find.text(l10n.splitE8Body('Rp 0', 'Rp 30.000')), findsOneWidget);
      await tester.tap(find.text(l10n.splitE8Delete));
      await tester.pumpAndSettle();
      verify(() => bloc.add(const SplitDeleteRecordConfirmed())).called(1);
    },
  );

  testWidgets(
    'T21.14 · C9: NotSignedInFailure → SnackBar sesi berakhir, tetap di editor',
    (tester) async {
      whenListen(
        bloc,
        Stream.fromIterable([st(failure: const NotSignedInFailure())]),
        initialState: st(),
      );
      await buka(tester);
      expect(find.text(l10n.splitSessionExpired), findsOneWidget);
      expect(find.byType(SplitEditorPage), findsOneWidget);
    },
  );

  testWidgets(
    'T21.15 · E13: notFound → ke /split + SnackBar "sudah dihapus" SEKALI',
    (tester) async {
      whenListen(
        bloc,
        Stream.fromIterable([
          st(status: SplitEditorStatus.notFound),
          st(status: SplitEditorStatus.notFound, dirty: false),
        ]),
        initialState: st(status: SplitEditorStatus.loading),
      );
      await buka(tester);
      expect(find.text('RIWAYAT'), findsOneWidget);
      expect(find.text(l10n.splitNotFound), findsOneWidget);
    },
  );

  testWidgets('M1 · ValidationFailure → SnackBar "belum tersimpan" SEKALI', (
    tester,
  ) async {
    whenListen(
      bloc,
      Stream.fromIterable([
        st(status: SplitEditorStatus.saving),
        st(failure: const ValidationFailure()),
        st(failure: const ValidationFailure(), title: 'x'),
      ]),
      initialState: st(),
    );
    await buka(tester);
    expect(find.text(l10n.splitSaveFailed), findsOneWidget);
    expect(find.byType(SplitEditorPage), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing); // tak ada pesan kedua
  });

  testWidgets(
    'M9 · gagal dibaca → /split + SATU SnackBar "gagal dibuka", bukan "sudah dihapus" / "belum tersimpan"',
    (tester) async {
      whenListen(
        bloc,
        Stream.fromIterable([
          st(
            status: SplitEditorStatus.notFound,
            dirty: false,
            failure: const CacheFailure(),
          ),
        ]),
        initialState: st(status: SplitEditorStatus.loading, dirty: false),
      );
      await buka(tester);
      expect(find.text('RIWAYAT'), findsOneWidget);
      expect(find.text(l10n.splitLoadFailed), findsOneWidget);
      // Habiskan antrean SnackBar: tak ada pesan kedua yang menyusul.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(l10n.splitNotFound), findsNothing);
        expect(find.text(l10n.splitSaveFailed), findsNothing);
      }
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'T21.16 · avatar penugasan: Semantics "{item}, ditanggung …" & target tap ≥ 48dp',
    (tester) async {
      when(() => bloc.state).thenReturn(
        st(
          mode: SplitMode.itemized,
          equalTotal: null,
          items: const [
            SplitItem(
              id: 'i0',
              name: 'es teh',
              amount: 9000,
              assignees: ['p0', 'p1', 'p2'],
            ),
          ],
        ),
      );
      final semantik = tester.ensureSemantics();
      await buka(tester);
      expect(
        find.bySemanticsLabel(
          l10n.splitItemAssignSemantics(
            'es teh',
            '${l10n.splitMe}, Raka, Sinta',
          ),
        ),
        findsWidgets,
      );
      final avatar = find.byKey(const ValueKey('avatar-i0-p1'));
      expect(tester.getSize(avatar).height, greaterThanOrEqualTo(48));
      await tester.tap(avatar);
      verify(
        () => bloc.add(const SplitItemAssigneeToggled('i0', 'p1')),
      ).called(1);
      semantik.dispose();
    },
  );

  testWidgets(
    'T21.17 · S-D8: split tercatat & tanggal dipindah → keterangan catatan ikut pindah',
    (tester) async {
      when(() => bloc.state).thenReturn(
        st(isRecorded: true, originalDayKey: 20260920, isEdit: true),
      );
      await buka(tester);
      expect(find.text(l10n.splitDateMovesRecord), findsOneWidget);
    },
  );

  testWidgets(
    'T21.19 · V9: mode Edit — judul & PPN terisi dari split (bukan field kosong)',
    (tester) async {
      // ListView malas: blok judul / biaya ada di bawah, perlu layar tinggi.
      layarSempit(tester, lebar: 400, tinggi: 2400);
      when(() => bloc.state).thenReturn(
        st(
          isEdit: true,
          title: 'Galon',
          mode: SplitMode.itemized,
          equalTotal: null,
          items: const [
            SplitItem(
              id: 'i0',
              name: 'nasi',
              amount: 50000,
              assignees: ['p0', 'p1', 'p2'],
            ),
          ],
          taxBp: 1150,
        ),
      );
      await buka(tester);
      expect(find.widgetWithText(TextField, 'Galon'), findsOneWidget);
      expect(find.widgetWithText(TextField, '11,5'), findsOneWidget);
    },
  );

  testWidgets(
    'T21.20 · V10: saat saving, input editor tak bisa disentuh (AbsorbPointer)',
    (tester) async {
      when(() => bloc.state).thenReturn(st(status: SplitEditorStatus.saving));
      await buka(tester, spinner: true);
      final penyerap = tester.widget<AbsorbPointer>(
        find
            .ancestor(
              of: find.byType(SplitParticipantChips),
              matching: find.byType(AbsorbPointer),
            )
            .first,
      );
      expect(penyerap.absorbing, isTrue);
    },
  );

  testWidgets(
    'T21.21 · V19: bagian Rp 0 → peringatan non-blokir; "Lihat hasil" tetap aktif',
    (tester) async {
      when(() => bloc.state).thenReturn(
        st(
          mode: SplitMode.itemized,
          equalTotal: null,
          items: const [
            SplitItem(
              id: 'i0',
              name: 'kerupuk',
              amount: 1,
              assignees: ['p0', 'p1', 'p2'],
            ),
            SplitItem(id: 'i1', name: 'nasi', amount: 30000, assignees: ['p0']),
          ],
        ),
      );
      await buka(tester);
      expect(find.text(l10n.splitZeroShareWarning('Rp 0')), findsOneWidget);
      await tester.tap(find.text(l10n.splitSeeResult));
      verify(() => bloc.add(const SplitSaveRequested())).called(1);
    },
  );

  testWidgets('T21.22 · V8: label "Belum ditanggung" ≥ 4,5:1 di cardLight', (
    tester,
  ) async {
    when(() => bloc.state).thenReturn(
      st(
        mode: SplitMode.itemized,
        equalTotal: null,
        items: const [
          SplitItem(id: 'i0', name: 'parkir', amount: 2000, assignees: []),
        ],
      ),
    );
    await buka(tester);
    final w = tester.widget<Text>(find.text(l10n.splitItemUnassigned));
    expect(
      rasioKontras(w.style!.color!, AppColors.cardLight),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets(
    'T21.18 · override aktif → keterangan + "Pakai hitungan otomatis" → SplitTotalOverrideChanged(null)',
    (tester) async {
      // ListView malas: blok judul / biaya ada di bawah, perlu layar tinggi.
      layarSempit(tester, lebar: 400, tinggi: 2400);
      when(() => bloc.state).thenReturn(
        st(
          mode: SplitMode.itemized,
          equalTotal: null,
          items: const [
            SplitItem(
              id: 'i0',
              name: 'nasi',
              amount: 50000,
              assignees: ['p0', 'p1', 'p2'],
            ),
          ],
          totalOverride: 60000,
        ),
      );
      await buka(tester);
      expect(find.text(l10n.splitOverrideInactive), findsOneWidget);
      await tester.tap(find.text(l10n.splitUseAutoTotal));
      verify(() => bloc.add(const SplitTotalOverrideChanged(null))).called(1);
    },
  );

  // ── Koreksi desain (sesi #1) & keputusan pemilik 2026-12-23 ──

  List<SplitParticipant> duaPuluh() => [
    _aku,
    for (var i = 1; i < 19; i++)
      SplitParticipant(id: 'p$i', name: 'Teman$i', isMe: false, sharing: true),
    const SplitParticipant(
      id: 'p19',
      name: 'Zainal',
      isMe: false,
      sharing: true,
    ),
  ];

  Finder diPanel(Finder f) =>
      find.descendant(of: find.byType(SplitSharePanel), matching: f);

  testWidgets(
    'T21.24 · 20 peserta di 320x568, panel dibuka: tanpa overflow, rincian bisa digulir, "Lihat hasil" tetap terlihat',
    (tester) async {
      layarSempit(tester, tinggi: 568);
      when(
        () => bloc.state,
      ).thenReturn(st(orang: duaPuluh(), equalTotal: 900000000));
      await buka(tester);
      await tester.tap(find.text(l10n.splitYourShare));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final rincian = find.byKey(const ValueKey('panel-rincian'));
      expect(rincian, findsOneWidget);
      // Rincian dibatasi maks 40% tinggi layar.
      expect(
        tester.getSize(rincian).height,
        lessThanOrEqualTo(568 * 0.4 + 0.5),
      );
      final zainal = diPanel(find.text('Zainal'));
      final kotak = tester.getRect(rincian);
      // Orang terakhir awalnya di luar jendela rincian (perlu digulir).
      expect(
        kotak.contains(tester.getCenter(zainal)),
        isFalse,
        reason: 'orang ke-20 seharusnya di luar jendela sebelum digulir',
      );
      await tester.drag(rincian, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(zainal, findsOneWidget);
      // ...dan setelah digulir benar-benar tampil di dalam jendela rincian.
      expect(kotak.contains(tester.getCenter(zainal)), isTrue);
      expect(diPanel(find.text('Zainal')), findsOneWidget);
      final tombol = find.text(l10n.splitSeeResult);
      expect(tester.getBottomLeft(tombol).dy, lessThanOrEqualTo(568));
      await tester.tap(tombol);
      verify(() => bloc.add(const SplitSaveRequested())).called(1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'T21.25 · tap ringkasan membuka rincian; terlipat = satu baris ringkas; keyboard menyembunyikan keduanya',
    (tester) async {
      when(() => bloc.state).thenReturn(st());
      await buka(tester);
      final ringkas = find.byKey(const ValueKey('panel-ringkas-lain'));
      final rincian = find.byKey(const ValueKey('panel-rincian'));
      expect(ringkas, findsOneWidget);
      expect(rincian, findsNothing);
      expect(
        tester.widget<Text>(ringkas).data,
        'Raka Rp 30.000 · Sinta Rp 30.000',
      );
      expect(tester.widget<Text>(ringkas).maxLines, 1);
      // Tap pada ringkasan (BUKAN pegangan) membuka rincian.
      await tester.tap(find.text(l10n.splitYourShare));
      await tester.pumpAndSettle();
      expect(rincian, findsOneWidget);
      expect(ringkas, findsNothing);
      // Keyboard terbuka → rincian & baris ringkas tersembunyi; angka + tombol tetap.
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(rincian, findsNothing);
      expect(ringkas, findsNothing);
      expect(find.text('Rp 30.000'), findsOneWidget);
      expect(find.text(l10n.splitSeeResult), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      // Terlipat lagi lewat tap yang sama.
      await tester.tap(find.text(l10n.splitYourShare));
      await tester.pumpAndSettle();
      expect(ringkas, findsOneWidget);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'T21.26 · saving (${dark ? 'gelap' : 'terang'}): spinner ≥ 3:1 dari latar panel; label tombol nonaktif ≥ 4,5:1',
      (tester) async {
        when(() => bloc.state).thenReturn(st(status: SplitEditorStatus.saving));
        await buka(tester, dark: dark, spinner: true);
        final panel = tester.widget<Container>(
          find.byKey(const ValueKey('split-share-panel')),
        );
        final latar = (panel.decoration! as BoxDecoration).color!;
        final spinner = tester.widget<CircularProgressIndicator>(
          diPanel(find.byType(CircularProgressIndicator)),
        );
        expect(spinner.color, isNotNull);
        expect(rasioKontras(spinner.color!, latar), greaterThanOrEqualTo(3));
        final tombol = tester.widget<FilledButton>(
          diPanel(find.byType(FilledButton)),
        );
        expect(tombol.onPressed, isNull);
        final bgTombol = tombol.style!.backgroundColor!.resolve({
          WidgetState.disabled,
        })!;
        final fgTombol = tombol.style!.foregroundColor!.resolve({
          WidgetState.disabled,
        })!;
        final bgNyata = Color.alphaBlend(bgTombol, latar);
        expect(rasioKontras(fgTombol, bgNyata), greaterThanOrEqualTo(4.5));
      },
    );
  }

  testWidgets(
    'T21.27 · Rika & Rina: nama di bawah avatar, tap nama = toggle orang yang benar, Semantics memuat nama + selected',
    (tester) async {
      const rika = SplitParticipant(
        id: 'p1',
        name: 'Rika',
        isMe: false,
        sharing: true,
      );
      const rina = SplitParticipant(
        id: 'p2',
        name: 'Rina',
        isMe: false,
        sharing: true,
      );
      when(() => bloc.state).thenReturn(
        st(
          orang: const [_aku, rika, rina],
          mode: SplitMode.itemized,
          equalTotal: null,
          items: const [
            SplitItem(
              id: 'i0',
              name: 'sate',
              amount: 30000,
              assignees: ['p0', 'p1'],
            ),
          ],
        ),
      );
      final semantik = tester.ensureSemantics();
      await buka(tester);
      final selRika = find.byKey(const ValueKey('avatar-i0-p1'));
      final namaRika = find.descendant(
        of: find.byKey(const ValueKey('avatar-cell-i0-p1')),
        matching: find.text('Rika'),
      );
      final namaRina = find.descendant(
        of: find.byKey(const ValueKey('avatar-cell-i0-p2')),
        matching: find.text('Rina'),
      );
      expect(namaRika, findsOneWidget);
      expect(namaRina, findsOneWidget);
      // Nama berada DI BAWAH bulatan avatar.
      expect(
        tester.getTopLeft(namaRika).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(selRika).dy - 0.5),
      );
      // Tap pada teks nama → peserta yang benar.
      await tester.tap(namaRina);
      verify(
        () => bloc.add(const SplitItemAssigneeToggled('i0', 'p2')),
      ).called(1);
      verifyNever(() => bloc.add(const SplitItemAssigneeToggled('i0', 'p1')));
      // Semantics: nama lengkap + status selected + button.
      final sRika = tester.getSemantics(
        find.byKey(const ValueKey('avatar-cell-i0-p1')),
      );
      final sRina = tester.getSemantics(
        find.byKey(const ValueKey('avatar-cell-i0-p2')),
      );
      expect(sRika.label, contains('Rika'));
      expect(sRina.label, contains('Rina'));
      expect(sRika.label, isNot(contains('Rina')));
      expect(sRika.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      expect(sRina.flagsCollection.isSelected.toBoolOrNull(), isFalse);
      expect(sRika.flagsCollection.isButton, isTrue);
      semantik.dispose();
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'T21.28 · skala teks 2,0 di 320dp, Per item: tanpa overflow; galat judul ≥ 4,5:1 (${dark ? 'gelap' : 'terang'})',
      (tester) async {
        layarSempit(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        when(() => bloc.state).thenReturn(
          st(
            mode: SplitMode.itemized,
            equalTotal: null,
            title: 'j' * 61,
            items: const [
              SplitItem(
                id: 'i0',
                name: 'nasi goreng spesial',
                amount: 50000,
                assignees: ['p0', 'p1'],
              ),
            ],
          ),
        );
        await buka(tester, dark: dark);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text(l10n.splitTextTooLong),
          300,
          scrollable: find
              .descendant(
                of: find.byType(ListView).first,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(tester.takeException(), isNull);
        final galat = tester.widget<Text>(find.text(l10n.splitTextTooLong));
        final latar = dark ? AppColors.bgDark : AppColors.bgLight;
        expect(
          rasioKontras(galat.style!.color!, latar),
          greaterThanOrEqualTo(4.5),
        );
      },
    );
  }

  for (final dark in [false, true]) {
    testWidgets(
      'T21.29 · kontras TextButton di editor ≥ 4,5:1 (${dark ? 'gelap' : 'terang'}): "Tambah item", ikonnya, "Pakai hitungan otomatis"',
      (tester) async {
        layarSempit(tester, lebar: 400, tinggi: 2400);
        when(() => bloc.state).thenReturn(
          st(
            mode: SplitMode.itemized,
            equalTotal: null,
            items: const [
              SplitItem(
                id: 'i0',
                name: 'nasi',
                amount: 50000,
                assignees: ['p0', 'p1', 'p2'],
              ),
            ],
            totalOverride: 60000,
          ),
        );
        await buka(tester, dark: dark);
        await tester.pumpAndSettle();
        final latar = dark ? AppColors.bgDark : AppColors.bgLight;
        Color warnaTeks(String t) {
          final rp = tester.renderObject<RenderParagraph>(find.text(t));
          return rp.text.style!.color!;
        }

        expect(
          rasioKontras(warnaTeks(l10n.splitAddItem), latar),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          rasioKontras(warnaTeks(l10n.splitUseAutoTotal), latar),
          greaterThanOrEqualTo(4.5),
        );
        final ikon = tester.element(
          find.descendant(
            of: find.widgetWithText(TextButton, l10n.splitAddItem),
            matching: find.byIcon(Icons.add_rounded),
          ),
        );
        expect(
          rasioKontras(IconTheme.of(ikon).color!, latar),
          greaterThanOrEqualTo(4.5),
        );
      },
    );
  }

  // #301 — ikon primary di atas chip gelap hanya ±2,6:1.
  for (final dark in [false, true]) {
    testWidgets(
      'ikon "+" chip Tambah nama ≥ 3:1 (${dark ? 'gelap' : 'terang'})',
      (tester) async {
        when(() => bloc.state).thenReturn(st());
        await buka(tester, dark: dark);
        final ikon = find.descendant(
          of: find.widgetWithText(ActionChip, l10n.splitAddPerson),
          matching: find.byIcon(Icons.add_rounded),
        );
        final warna =
            tester.widget<Icon>(ikon).color ??
            IconTheme.of(tester.element(ikon)).color!;
        final latar = dark
            ? [AppColors.surfaceDark, AppColors.bgDark]
            : [AppColors.surfaceLight, AppColors.bgLight];
        for (final l in latar) {
          expect(rasioKontras(warna, l), greaterThanOrEqualTo(3));
        }
      },
    );
  }

  /// Bloc sungguhan, mode Per item, [n] item ditanggung Aku + Raka.
  Future<SplitEditorBloc> blocNyata(WidgetTester tester, int n) async {
    final defaults = _Defaults();
    final prefs = _Prefs();
    registerFallbackValue(const NoParams());
    when(() => defaults(any())).thenAnswer(
      (_) async => const Right(
        SplitDefaults(mode: SplitMode.itemized, category: 'food'),
      ),
    );
    when(() => prefs.read()).thenAnswer(
      (_) async => PreferencesEntity.defaults.copyWith(displayName: 'Devano'),
    );
    final b = SplitEditorBloc(
      getDefaults: defaults,
      watchSplit: _Watch(),
      preferences: prefs,
      clock: FixedClock(DateTime(2026, 9, 24, 19, 30)),
      previewSave: _Preview(),
      commitSave: _Commit(),
    )..add(const SplitEditorOpened());
    // testWidgets memakai FakeAsync: tunggu stream bloc di zona asli.
    await tester.runAsync(
      () => b.stream.firstWhere((s) => s.status != SplitEditorStatus.loading),
    );
    b.add(const SplitPersonAdded('Raka'));
    for (var i = 0; i < n; i++) {
      b
        ..add(SplitItemAdded('item $i', 10000))
        ..add(SplitItemAssigneeToggled('i$i', 'p0'))
        ..add(SplitItemAssigneeToggled('i$i', 'p1'));
    }
    await tester.runAsync(pumpEventQueue);
    addTearDown(b.close);
    return b;
  }

  Finder kolomTax() => find.widgetWithText(TextField, l10n.splitTaxLabel);
  bool tombolAktif(WidgetTester t) =>
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, l10n.splitSeeResult),
          )
          .onPressed !=
      null;

  testWidgets(
    'T21.32 · persen tak sah: galat di field + status di panel, "Lihat hasil" nonaktif; dibetulkan → pulih',
    (tester) async {
      layarSempit(tester, lebar: 400, tinggi: 2400);
      nyata = await blocNyata(tester, 1);
      await buka(tester);
      expect(find.text(l10n.splitYourShare), findsOneWidget);
      expect(tombolAktif(tester), isTrue);

      await tester.enterText(kolomTax(), '11,555');
      await tester.pump();
      // Satu di field, satu di panel (kotak status `caution`).
      expect(find.text(l10n.splitPercentHint), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('split-share-panel')),
          matching: find.text(l10n.splitPercentHint),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.splitYourShare), findsNothing);
      // Baris ringkas orang lain ikut disembunyikan selama galat.
      expect(find.byKey(const ValueKey('panel-ringkas-lain')), findsNothing);
      expect(tombolAktif(tester), isFalse);
      expect(nyata!.state.taxBp, 0, reason: 'bp sah terakhir tak berubah');

      await tester.enterText(kolomTax(), '11,5');
      await tester.pump();
      expect(find.text(l10n.splitPercentHint), findsNothing);
      expect(find.text(l10n.splitYourShare), findsOneWidget);
      expect(find.byKey(const ValueKey('panel-ringkas-lain')), findsOneWidget);
      expect(tombolAktif(tester), isTrue);
      expect(nyata!.state.taxBp, 1150);
    },
  );

  testWidgets(
    'M12 · persen salah ketik + total diisi → Bagianmu tampil & tombol aktif, galat di field tetap; dihapus → terkunci lagi',
    (tester) async {
      layarSempit(tester, lebar: 400, tinggi: 2400);
      nyata = await blocNyata(tester, 1);
      await buka(tester);
      await tester.enterText(kolomTax(), '11,555');
      await tester.pump();
      expect(tombolAktif(tester), isFalse);

      nyata!.add(const SplitTotalOverrideChanged(10000)); // = hitungan
      await tester.pumpAndSettle();
      expect(tombolAktif(tester), isTrue);
      expect(find.text(l10n.splitYourShare), findsOneWidget);
      expect(find.byKey(const ValueKey('panel-persen-tak-sah')), findsNothing);
      expect(find.byKey(const ValueKey('panel-ringkas-lain')), findsOneWidget);
      expect(find.text(l10n.splitPercentHint), findsOneWidget); // hanya field
      expect(find.text(l10n.splitOverrideInactive), findsOneWidget);

      await tester.tap(find.text(l10n.splitUseAutoTotal));
      await tester.pumpAndSettle();
      expect(tombolAktif(tester), isFalse);
      expect(
        find.byKey(const ValueKey('panel-persen-tak-sah')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'T21.33 · 30 item: galat bertahan lintas gulir jauh & tambah item (tak pernah "galat tak terlihat tetapi terkunci")',
    (tester) async {
      layarSempit(tester, lebar: 400, tinggi: 800);
      nyata = await blocNyata(tester, 30);
      await buka(tester);
      final daftar = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(kolomTax(), 300, scrollable: daftar);
      await tester.enterText(kolomTax(), '11,555');
      await tester.pump();
      expect(nyata!.state.canSave, isFalse);
      // Field yang berfokus ditahan hidup oleh EditableText sendiri; lepaskan
      // fokus supaya yang diuji benar-benar keep-alive blok biaya.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();

      // Gulir jauh ke atas (blok keluar dari viewport + cache extent).
      await tester.drag(daftar, const Offset(0, 20000));
      await tester.pumpAndSettle();
      await tester.drag(daftar, const Offset(0, 20000));
      await tester.pumpAndSettle();
      // Tambah item saat blok di luar layar: indeksnya bergeser.
      nyata!
        ..add(const SplitItemAdded('baru', 5000))
        ..add(const SplitItemAssigneeToggled('i30', 'p0'))
        ..add(const SplitItemAssigneeToggled('i30', 'p1'));
      await tester.pumpAndSettle();
      expect(nyata!.state.canSave, isFalse, reason: 'terkunci selama galat');

      await tester.scrollUntilVisible(kolomTax(), 300, scrollable: daftar);
      await tester.pump();
      // Terkunci ⇒ galat HARUS terlihat di field (teks lama masih ada).
      expect(find.widgetWithText(TextField, '11,555'), findsOneWidget);
      expect(find.text(l10n.splitPercentHint), findsWidgets);
      expect(nyata!.state.taxInputInvalid, isTrue);
      expect(tombolAktif(tester), isFalse);
    },
  );

  testWidgets(
    'T21.34 · blok dipasang baru saat flag galat true → kirim Changed(bp sah) supaya layar & state cocok',
    (tester) async {
      layarSempit(tester, lebar: 400, tinggi: 2400);
      final kirim = <SplitEditorEvent>[];
      final s = st(
        mode: SplitMode.itemized,
        equalTotal: null,
        taxBp: 1150,
      ).copyWith(taxInputInvalid: true);
      await tester.pumpWidget(
        splitTestApp(
          l10n: l10n,
          home: Scaffold(
            body: ListView(
              children: [SplitFeesBlock(state: s, onEvent: kirim.add)],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.widgetWithText(TextField, '11,5'), findsOneWidget);
      expect(kirim, [const SplitTaxChanged(1150)]);
    },
  );

  testWidgets('T21.34b · flag false saat dipasang → tak ada event sinkron', (
    tester,
  ) async {
    final kirim = <SplitEditorEvent>[];
    final s = st(mode: SplitMode.itemized, equalTotal: null, taxBp: 1150);
    await tester.pumpWidget(
      splitTestApp(
        l10n: l10n,
        home: Scaffold(
          body: ListView(
            children: [SplitFeesBlock(state: s, onEvent: kirim.add)],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(kirim, isEmpty);
  });

  // ── Uji emulator 2026-12-24 (U1, U4) ──

  for (final dark in [false, true]) {
    testWidgets(
      'U1 · semua isian = kotak sewarna latar + garis tepi ≥ 3:1 (${dark ? 'gelap' : 'terang'})',
      (tester) async {
        layarSempit(tester, lebar: 400, tinggi: 2400);
        final latar = dark ? AppColors.bgDark : AppColors.bgLight;
        void periksa(List<String> label) {
          final kotak = tester
              .widgetList<InputDecorator>(find.byType(InputDecorator))
              .toList();
          expect(kotak, hasLength(label.length));
          for (final k in kotak) {
            // Warna AKHIR kotak: tanpa isi = latar layar tembus.
            final isi = k.decoration.filled!
                ? k.decoration.fillColor!
                : Colors.transparent;
            expect(Color.alphaBlend(isi, latar), latar);
            final tepi = k.decoration.enabledBorder! as OutlineInputBorder;
            expect(
              rasioKontras(tepi.borderSide.color, latar),
              greaterThanOrEqualTo(3),
            );
          }
          for (final l in label) {
            expect(
              find.descendant(
                of: find.byType(InputDecorator),
                matching: find.text(l),
              ),
              findsOneWidget,
              reason: l,
            );
          }
        }

        when(() => bloc.state).thenReturn(st(equalTotal: null));
        await buka(tester, dark: dark);
        periksa([
          l10n.splitPayerRow(l10n.splitMe),
          l10n.splitTotalOnReceipt,
          l10n.splitTitleLabel,
          l10n.splitDateLabel,
        ]);

        await tester.pumpWidget(const SizedBox());
        when(
          () => bloc.state,
        ).thenReturn(st(mode: SplitMode.itemized, equalTotal: null));
        await buka(tester, dark: dark);
        periksa([
          l10n.splitPayerRow(l10n.splitMe),
          l10n.splitTaxLabel,
          l10n.splitServiceLabel,
          l10n.splitDiscountLabel,
          l10n.splitTotalOnReceipt,
          l10n.splitTitleLabel,
          l10n.splitDateLabel,
        ]);
      },
    );
  }

  testWidgets(
    'U1 · Total kosong: tombol ber-ikon keypad, tinggi ≥ 48, ketuk → keypad',
    (tester) async {
      when(() => bloc.state).thenReturn(st(equalTotal: null));
      await buka(tester);
      final kotak = find.ancestor(
        of: find.text(l10n.splitTotalOnReceipt),
        matching: find.byType(InputDecorator),
      );
      expect(
        find.descendant(
          of: kotak,
          matching: find.byIcon(Icons.dialpad_rounded),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(kotak).height, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(find.text(l10n.splitTotalOnReceipt)),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await tester.tap(kotak);
      await tester.pumpAndSettle();
      expect(find.byType(AmountKeypad), findsOneWidget);
      // U6 — sheet keypad sewarna latar layar.
      final sheet = tester
          .widgetList<Container>(
            find.ancestor(
              of: find.byType(AmountKeypad),
              matching: find.byType(Container),
            ),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .first;
      expect(sheet.color, AppColors.bgLight);
    },
  );

  testWidgets('U4 · Tanggal: nilai di dalam kotak, sejajar isian lain', (
    tester,
  ) async {
    layarSempit(tester, lebar: 400, tinggi: 1600);
    when(() => bloc.state).thenReturn(st(title: 'Warung'));
    await buka(tester);
    expect(
      tester.getTopLeft(find.text('Kamis, 24 Sep 2026')).dx,
      moreOrLessEquals(tester.getTopLeft(find.text('Warung')).dx, epsilon: 0.5),
    );
  });

  testWidgets('U6 · sheet pilih pembayar sewarna latar', (tester) async {
    when(() => bloc.state).thenReturn(st());
    await buka(tester);
    await tester.tap(find.text(l10n.splitPayerRow(l10n.splitMe)));
    await tester.pumpAndSettle();
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
      AppColors.bgLight,
    );
  });
}
