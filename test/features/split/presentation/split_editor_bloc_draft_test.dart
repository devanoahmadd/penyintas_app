import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:penyintas_app/core/error/failures.dart';
import 'package:penyintas_app/core/usecases/usecase.dart';
import 'package:penyintas_app/core/utils/app_clock.dart';
import 'package:penyintas_app/features/preferences/domain/entities/preferences_entity.dart';
import 'package:penyintas_app/features/preferences/domain/repositories/preferences_repository.dart';
import 'package:penyintas_app/features/split/domain/entities/split_defaults.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_load.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_name_issue.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/usecases/commit_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/get_split_defaults.dart';
import 'package:penyintas_app/features/split/domain/usecases/preview_save_split.dart';
import 'package:penyintas_app/features/split/domain/usecases/watch_split.dart';
import 'package:penyintas_app/features/split/presentation/bloc/split_editor_bloc.dart';

class _Defaults extends Mock implements GetSplitDefaults {}

class _Watch extends Mock implements WatchSplit {}

class _Prefs extends Mock implements PreferencesRepository {}

class _Preview extends Mock implements PreviewSaveSplit {}

class _Commit extends Mock implements CommitSaveSplit {}

final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  late _Defaults defaults;
  late _Watch watch;
  late _Prefs prefs;

  setUpAll(() => registerFallbackValue(const NoParams()));
  setUp(() {
    defaults = _Defaults();
    watch = _Watch();
    prefs = _Prefs();
    when(() => defaults(any())).thenAnswer(
      (_) async =>
          const Right(SplitDefaults(mode: SplitMode.equal, category: 'food')),
    );
    when(() => prefs.read()).thenAnswer(
      (_) async => PreferencesEntity.defaults.copyWith(displayName: 'Devano'),
    );
  });

  SplitEditorBloc bangun() => SplitEditorBloc(
    getDefaults: defaults,
    watchSplit: watch,
    preferences: prefs,
    clock: FixedClock(DateTime(2026, 9, 24, 19, 30)),
    previewSave: _Preview(),
    commitSave: _Commit(),
  );

  Future<SplitEditorBloc> terbuka({String? splitId}) async {
    final b = bangun()..add(SplitEditorOpened(splitId: splitId));
    await b.stream.firstWhere((s) => s.status != SplitEditorStatus.loading);
    return b;
  }

  Future<SplitEditorState> setelah(
    SplitEditorBloc b,
    List<SplitEditorEvent> ev,
  ) async {
    for (final e in ev) {
      b.add(e);
    }
    await pumpEventQueue();
    return b.state;
  }

  /// Per item sah: satu item ditanggung Aku (hasil sah, canSave true).
  Future<SplitEditorBloc> perItemSah() async {
    final b = await terbuka();
    await setelah(b, [
      const SplitPersonAdded('Raka'),
      const SplitModeChanged(SplitMode.itemized),
      const SplitItemAdded('nasi', 50000),
      const SplitItemAssigneeToggled('i0', 'p0'),
      const SplitItemAssigneeToggled('i0', 'p1'),
    ]);
    expect(b.state.canSave, isTrue);
    return b;
  }

  test(
    'T18.1 · buka baru: UUID v4, Aku penanggung & pembayar, tanggal hari ini lokal (C3), Rata default',
    () async {
      final b = await terbuka();
      final s = b.state;
      expect(s.status, SplitEditorStatus.editing);
      expect(s.splitId, matches(_uuidV4));
      expect(
        s.participants.single,
        const SplitParticipant(id: 'p0', name: '', isMe: true, sharing: true),
      );
      expect(s.payerId, 'p0');
      expect(s.dayKey, 20260924);
      expect(s.mode, SplitMode.equal);
      expect(s.dirty, isFalse);
      expect(s.isEdit, isFalse);
    },
  );

  test(
    'T18.2 · default mode diturunkan dari data: split terbaru Per item → Per item (S-C7)',
    () async {
      when(() => defaults(any())).thenAnswer(
        (_) async => const Right(
          SplitDefaults(mode: SplitMode.itemized, category: 'food'),
        ),
      );
      expect((await terbuka()).state.mode, SplitMode.itemized);
    },
  );

  test('T18.3 · splitId tetap sama sepanjang sesi editor (S-D1)', () async {
    final b = await terbuka();
    final id = b.state.splitId;
    final s = await setelah(b, [
      const SplitPersonAdded('Raka'),
      const SplitEqualTotalChanged(90000),
    ]);
    expect(s.splitId, id);
  });

  test(
    'T18.4 · tambah orang: trim; kosong, > 30 grapheme, dan orang ke-21 diabaikan (E6)',
    () async {
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitPersonAdded('  Raka  '),
        const SplitPersonAdded('   '),
        SplitPersonAdded('a' * 31),
      ]);
      expect(s.participants.map((p) => p.name), ['', 'Raka']);
      s = await setelah(b, [
        for (var i = 0; i < 25; i++) SplitPersonAdded('T$i'),
      ]);
      expect(s.participants, hasLength(20));
      expect(s.participants.last.id, 'p19');
    },
  );

  test(
    'T18.5 · nama = displayName → sameAsYou; sama dengan teman → duplicate (N6)',
    () async {
      final b = await terbuka();
      final s = await setelah(b, [
        const SplitPersonAdded('devano'),
        const SplitPersonAdded('Raka'),
        const SplitPersonAdded('RAKA'),
      ]);
      expect(s.result.nameIssues, const [
        SplitNameIssue('p1', SplitNameIssueKind.sameAsYou),
        SplitNameIssue('p3', SplitNameIssueKind.duplicate),
      ]);
      expect(s.result.invalidReasons.first, SplitInvalidReason.duplicateName);
    },
  );

  test(
    'T18.6 · hapus teman (E2): item miliknya jadi belum ditugaskan; pembayar terhapus → Aku; Aku tak bisa dihapus',
    () async {
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitModeChanged(SplitMode.itemized),
        const SplitPersonAdded('Raka'),
        const SplitItemAdded('ayam', 40000),
        const SplitItemAssigneeToggled('i0', 'p1'),
        const SplitPayerChanged('p1'),
        const SplitPersonRemoved('p1'),
        const SplitPersonRemoved('p0'),
      ]);
      expect(s.participants.map((p) => p.id), ['p0']);
      expect(s.items.single.assignees, isEmpty);
      expect(s.result.unassignedItemIds, {'i0'});
      expect(s.payerId, 'p0');
    },
  );

  test(
    'T18.7 · sakelar Aku (R5/L6): mati melepas Aku dari item; nyala memulihkan untuk item yang MASIH ada',
    () async {
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitModeChanged(SplitMode.itemized),
        const SplitPersonAdded('Raka'),
        const SplitItemAdded('nasi', 30000),
        const SplitItemAdded('teh', 5000),
        const SplitItemAssigneeToggled('i0', 'p0'),
        const SplitItemAssigneeToggled('i1', 'p0'),
        const SplitItemAssigneeToggled('i1', 'p1'),
        const SplitItemAdded('kopi', 8000), // Aku TIDAK pernah ikut item ini
        const SplitItemAssigneeToggled('i2', 'p1'),
        const SplitMeSharingToggled(),
      ]);
      expect(s.me.sharing, isFalse);
      expect(s.items.map((i) => i.assignees), [
        <String>[],
        ['p1'],
        ['p1'],
      ]);
      s = await setelah(b, [
        const SplitItemRemoved('i0'),
        const SplitMeSharingToggled(),
      ]);
      expect(s.me.sharing, isTrue);
      expect(s.items.map((i) => i.id), ['i1', 'i2']);
      expect(s.items[0].assignees.toSet(), {'p0', 'p1'});
      expect(s.items[1].assignees, [
        'p1',
      ]); // item tanpa Aku tak ikut dipulihkan
    },
  );

  test('T18.8 · Aku mati: tak bisa ditugaskan; myShare 0 (N2)', () async {
    final b = await terbuka();
    final s = await setelah(b, [
      const SplitPersonAdded('Raka'),
      const SplitEqualTotalChanged(90000),
      const SplitMeSharingToggled(),
      const SplitModeChanged(SplitMode.itemized),
      const SplitItemAdded('x', 1000),
      const SplitItemAssigneeToggled('i0', 'p0'),
      const SplitModeChanged(SplitMode.equal),
    ]);
    expect(s.items.single.assignees, isEmpty); // penugasan Aku diabaikan
    expect(s.result.myShare, 0);
    expect(s.result.shares, {'p1': 90000});
  });

  test(
    'T18.9 · ganti mode mempertahankan dua draft (E22); Per item → Rata kosong diisi otomatis (S-B3)',
    () async {
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitPersonAdded('Raka'),
        const SplitModeChanged(SplitMode.itemized),
        const SplitItemAdded('nasi', 30000),
        const SplitItemAssigneeToggled('i0', 'p0'),
        const SplitItemAdded('mie', 20000),
        const SplitItemAssigneeToggled('i1', 'p1'),
        const SplitModeChanged(SplitMode.equal),
      ]);
      expect(s.equalTotal, 50000);
      expect(s.items, hasLength(2));
      s = await setelah(b, [
        const SplitEqualTotalChanged(80000),
        const SplitModeChanged(SplitMode.itemized),
      ]);
      expect(s.items, hasLength(2));
      expect(s.equalTotal, 80000);
      expect(
        s.draft.equalTotal,
        isNull,
      ); // draft aktif hanya membawa mode aktif
    },
  );

  test(
    'T18.10 · override: aktif hanya bila ≠ hitungan; peringatan E4 di luar ½–2× subtotal',
    () async {
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitPersonAdded('Raka'),
        const SplitModeChanged(SplitMode.itemized),
        const SplitItemAdded('nasi', 50000),
        const SplitItemAssigneeToggled('i0', 'p0'),
        const SplitItemAssigneeToggled('i0', 'p1'),
        const SplitTotalOverrideChanged(50000),
      ]);
      expect(s.overrideActive, isFalse); // sama dengan hitungan
      s = await setelah(b, [const SplitTotalOverrideChanged(120000)]);
      expect([s.overrideActive, s.overrideWarning], [true, true]);
      s = await setelah(b, [const SplitTotalOverrideChanged(60000)]);
      expect([s.overrideActive, s.overrideWarning], [true, false]);
    },
  );

  test(
    'I2 · overrideActive: override == hitungan tetap aktif bila persen di luar rentang',
    () async {
      final b = await perItemSah();
      final s = await setelah(b, [
        const SplitTaxChanged(5000),
        const SplitTotalOverrideChanged(75000), // = 50.000 × 1,5
      ]);
      expect([s.totalOverride, s.result.helperTotal], [75000, 75000]);
      expect([s.overrideActive, s.canSave], [true, true]);
    },
  );

  test(
    'M2 · Simpan "Total di struk" tanpa ubah angka → tetap otomatis; tambah item → total ikut naik',
    () async {
      final b = await perItemSah();
      var s = await setelah(b, [const SplitTotalOverrideChanged(50000)]);
      expect(s.totalOverride, isNull);
      s = await setelah(b, [
        const SplitItemAdded('teh', 10000),
        const SplitItemAssigneeToggled('i1', 'p0'),
      ]);
      expect(s.result.grandTotal, 60000);
      expect(s.canSave, isTrue);
    },
  );

  test(
    'T18.11 · pajak 41% → taxOutOfRange (E21); dengan override aktif → bukan alasan',
    () async {
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitPersonAdded('Raka'),
        const SplitModeChanged(SplitMode.itemized),
        const SplitItemAdded('nasi', 50000),
        const SplitItemAssigneeToggled('i0', 'p0'),
        const SplitItemAssigneeToggled('i0', 'p1'),
        const SplitTaxChanged(4100),
      ]);
      expect(s.result.invalidReasons, [SplitInvalidReason.taxOutOfRange]);
      s = await setelah(b, [const SplitTotalOverrideChanged(60000)]);
      expect(s.result.isValid, isTrue);
    },
  );

  test(
    'T18.12 · buka edit: isi & mode split ITU SENDIRI (L6), dayKey asli, status tercatat',
    () async {
      when(() => watch('s1')).thenAnswer(
        (_) => Stream.value(
          Right(
            SplitLoaded(
              SplitRecord(
                header: SplitHeader(
                  id: 's1',
                  title: 'Galon',
                  dayKey: 20250101,
                  mode: SplitMode.equal,
                  total: 20000,
                  myShare: 10000,
                  paidByMe: true,
                  payloadState: SplitPayloadState.ok,
                  isRecorded: true,
                  createdAt: DateTime(2025),
                  updatedAt: DateTime(2025),
                ),
                payload: const SplitPayload(
                  draft: SplitDraft(
                    mode: SplitMode.equal,
                    participants: [
                      SplitParticipant(
                        id: 'p0',
                        name: '',
                        isMe: true,
                        sharing: true,
                      ),
                      SplitParticipant(
                        id: 'p1',
                        name: 'Raka',
                        isMe: false,
                        sharing: true,
                      ),
                    ],
                    payerId: 'p0',
                    equalTotal: 20000,
                  ),
                  result: SplitSnapshot(
                    cv: 1,
                    grandTotal: 20000,
                    shares: {'p0': 10000, 'p1': 10000},
                    meName: 'Devano',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      when(() => defaults(any())).thenAnswer(
        (_) async => const Right(
          SplitDefaults(mode: SplitMode.itemized, category: 'food'),
        ),
      );
      final s = (await terbuka(splitId: 's1')).state;
      expect(
        [s.isEdit, s.mode, s.title, s.dayKey, s.originalDayKey, s.isRecorded],
        [true, SplitMode.equal, 'Galon', 20250101, 20250101, true],
      );
      expect(s.splitId, 's1');
      expect(s.result.myShare, 10000);
    },
  );

  test(
    'T18.13 · buka edit split hilang / tak bisa dibuka / galat → notFound (E13)',
    () async {
      when(
        () => watch('x'),
      ).thenAnswer((_) => Stream.value(const Right(SplitMissing())));
      expect(
        (await terbuka(splitId: 'x')).state.status,
        SplitEditorStatus.notFound,
      );
      when(
        () => watch('y'),
      ).thenAnswer((_) => Stream.value(const Left(CacheFailure())));
      expect(
        (await terbuka(splitId: 'y')).state.status,
        SplitEditorStatus.notFound,
      );
    },
  );

  test(
    'M9 · buka edit: Left membawa failure (gagal dibaca); SplitMissing tanpa failure (memang hilang)',
    () async {
      when(
        () => watch('y'),
      ).thenAnswer((_) => Stream.value(const Left(CacheFailure())));
      expect((await terbuka(splitId: 'y')).state.failure, const CacheFailure());
      when(
        () => watch('x'),
      ).thenAnswer((_) => Stream.value(const Right(SplitMissing())));
      expect((await terbuka(splitId: 'x')).state.failure, isNull);
    },
  );

  test(
    'T18.14 · canSave: judul > 60 grapheme (C2) atau draft tak sah → false',
    () async {
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitPersonAdded('Raka'),
        const SplitEqualTotalChanged(90000),
      ]);
      expect(s.canSave, isTrue);
      s = await setelah(b, [SplitTitleChanged('a' * 61)]);
      expect([s.titleTooLong, s.canSave], [true, false]);
      s = await setelah(b, [
        const SplitTitleChanged('Warung'),
        const SplitEqualTotalChanged(1),
      ]);
      expect(s.canSave, isFalse); // totalBelowSharers
    },
  );

  test(
    'T18.15 · Review Focus #4: displayName null → teman bernama "Devano" sah; "Aku"/"Me" tetap ditolak',
    () async {
      when(() => prefs.read()).thenAnswer(
        (_) async => PreferencesEntity.defaults.copyWith(displayName: null),
      );
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitPersonAdded('Devano'),
        const SplitEqualTotalChanged(20000),
      ]);
      expect(s.meName, isNull);
      expect(s.result.isValid, isTrue);
      s = await setelah(b, [const SplitPersonAdded('Me')]);
      expect(s.result.nameIssues.single.kind, SplitNameIssueKind.sameAsYou);
    },
  );

  test(
    'T18.18 · V19: hasil sah dengan bagian Rp 0 → zeroShareWarning (non-blokir); tanpa bagian 0 → false',
    () async {
      final b = await terbuka();
      var s = await setelah(b, [
        const SplitPersonAdded('Raka'),
        const SplitPersonAdded('Sinta'),
        const SplitModeChanged(SplitMode.itemized),
        const SplitItemAdded('kerupuk', 1), // Rp 1 dibagi 3 → dua bagian 0
        const SplitItemAssigneeToggled('i0', 'p0'),
        const SplitItemAssigneeToggled('i0', 'p1'),
        const SplitItemAssigneeToggled('i0', 'p2'),
        const SplitItemAdded(
          'nasi',
          30000,
        ), // total ≥ penanggung (bukan totalBelowSharers)
        const SplitItemAssigneeToggled('i1', 'p0'),
      ]);
      expect(
        [s.result.isValid, s.zeroShareWarning, s.canSave],
        [true, true, true],
      );
      s = await setelah(b, [const SplitItemUpdated('i0', 'kerupuk', 3000)]);
      expect(s.zeroShareWarning, isFalse);
    },
  );

  test('T18.17 · setiap perubahan menandai dirty & menghitung ulang', () async {
    final b = await terbuka();
    final s = await setelah(b, [
      const SplitPersonAdded('Raka'),
      const SplitPersonAdded('Sinta'),
      const SplitEqualTotalChanged(90000),
    ]);
    expect(s.dirty, isTrue);
    expect(s.result.myShare, 30000);
  });

  test(
    'T18.19 · diskon negatif dijepit ke 0, juga saat override aktif',
    () async {
      final b = await terbuka();
      final s = await setelah(b, [
        const SplitPersonAdded('Raka'),
        const SplitModeChanged(SplitMode.itemized),
        const SplitItemAdded('nasi', 50000),
        const SplitItemAssigneeToggled('i0', 'p0'),
        const SplitItemAssigneeToggled('i0', 'p1'),
        const SplitTotalOverrideChanged(60000),
        const SplitDiscountChanged(-5000),
      ]);
      expect(s.overrideActive, isTrue);
      expect(s.discount, 0);
    },
  );

  test(
    'T21.30 · persen tak sah (PPN/Service): Rejected mengunci simpan, bp tetap; Changed sah membukanya',
    () async {
      final b = await perItemSah();
      await setelah(b, [const SplitTaxChanged(1150)]);

      var s = await setelah(b, [const SplitTaxInputRejected()]);
      expect(s.taxInputInvalid, isTrue);
      expect(s.taxBp, 1150, reason: 'bp sah terakhir tak berubah');
      expect(s.canSave, isFalse);
      s = await setelah(b, [const SplitTaxChanged(1100)]);
      expect(s.taxInputInvalid, isFalse);
      expect(s.canSave, isTrue);

      await setelah(b, [const SplitServiceChanged(500)]);
      s = await setelah(b, [const SplitServiceInputRejected()]);
      expect(s.serviceInputInvalid, isTrue);
      expect(s.serviceBp, 500);
      expect(s.canSave, isFalse);
      s = await setelah(b, [const SplitServiceChanged(550)]);
      expect(s.serviceInputInvalid, isFalse);
      expect(s.canSave, isTrue);
    },
  );

  test(
    'T21.30b · M12: persen tak sah TIDAK mengunci simpan saat override aktif; override dihapus → terkunci',
    () async {
      final b = await perItemSah();
      await setelah(b, [const SplitTotalOverrideChanged(60000)]);
      expect(b.state.overrideActive, isTrue);
      var s = await setelah(b, [const SplitTaxInputRejected()]);
      expect([s.canSave, s.result.grandTotal], [true, 60000]);
      s = await setelah(b, [const SplitTotalOverrideChanged(null)]);
      expect(s.canSave, isFalse);
    },
  );

  test(
    'M12 · persen tak terbaca + total diisi (≠ / = hitungan) → bisa simpan, override dipertahankan & aktif; dihapus → terkunci lagi',
    () async {
      for (final galat in const [
        SplitTaxInputRejected(),
        SplitServiceInputRejected(),
      ]) {
        final b = await perItemSah();
        var s = await setelah(b, [galat]);
        expect(s.canSave, isFalse); // tanpa override: tetap terkunci
        for (final total in [60000, 50000]) {
          s = await setelah(b, [SplitTotalOverrideChanged(total)]);
          expect(s.result.helperTotal, 50000);
          expect([s.totalOverride, s.result.grandTotal], [total, total]);
          expect([s.overrideActive, s.canSave], [true, true]);
        }
        s = await setelah(b, [const SplitTotalOverrideChanged(null)]);
        expect([s.overrideActive, s.canSave], [false, false]);
      }
    },
  );

  test(
    'M12 · urutan sebaliknya: total = hitungan → null, lalu persen salah ketik → terkunci, Simpan total → terbuka',
    () async {
      final b = await perItemSah();
      var s = await setelah(b, [const SplitTotalOverrideChanged(50000)]);
      expect([s.totalOverride, s.canSave], [null, true]);
      s = await setelah(b, [const SplitTaxInputRejected()]);
      expect(s.canSave, isFalse);
      s = await setelah(b, [const SplitTotalOverrideChanged(50000)]);
      expect([s.totalOverride, s.canSave], [50000, true]);
    },
  );

  test(
    'M12 × M2 · persen dibetulkan / ganti mode → override yang sama dengan hitungan lepas, yang berbeda tetap',
    () async {
      for (final (sembuh, total, sisa) in const [
        (SplitTaxChanged(0), 50000, null),
        (SplitTaxChanged(0), 60000, 60000),
        (SplitModeChanged(SplitMode.equal), 50000, null),
        (SplitModeChanged(SplitMode.equal), 60000, 60000),
      ]) {
        final b = await perItemSah();
        final s = await setelah(b, [
          const SplitTaxInputRejected(),
          SplitTotalOverrideChanged(total),
          sembuh,
        ]);
        expect(s.totalOverride, sisa, reason: '$sembuh $total');
      }
      // Service masih galat: override belum boleh lepas.
      final b = await perItemSah();
      final s = await setelah(b, [
        const SplitTaxInputRejected(),
        const SplitServiceInputRejected(),
        const SplitTotalOverrideChanged(50000),
        const SplitTaxChanged(0),
      ]);
      expect([s.totalOverride, s.canSave], [50000, true]);
    },
  );

  test(
    'T21.31 · ganti mode ke Rata mereset kedua flag; di Rata flag tak memblokir',
    () async {
      final b = await perItemSah();
      await setelah(b, [
        const SplitTaxInputRejected(),
        const SplitServiceInputRejected(),
        const SplitEqualTotalChanged(90000),
      ]);
      // Flag diset tangan di mode Per item, lalu mode Rata.
      var s = await setelah(b, [const SplitModeChanged(SplitMode.equal)]);
      expect(s.taxInputInvalid, isFalse);
      expect(s.serviceInputInvalid, isFalse);
      expect(s.canSave, isTrue);
      // Kembali ke Per item: tak ada flag basi.
      s = await setelah(b, [const SplitModeChanged(SplitMode.itemized)]);
      expect(s.canSave, isTrue);
    },
  );

  test(
    'T21.31b · flag yang tertinggal tak memblokir mode Rata (guard di canSave)',
    () async {
      final b = await perItemSah();
      // Rejected saat Per item, lalu paksa mode Rata lewat state langsung.
      await setelah(b, [const SplitTaxInputRejected()]);
      final s = b.state.copyWith(mode: SplitMode.equal, equalTotal: 90000);
      expect(s.taxInputInvalid, isTrue);
      expect(s.percentInputInvalid, isFalse);
    },
  );
}
