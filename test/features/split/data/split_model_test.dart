import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/data/models/split_model.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';

import '../split_test_fixtures.dart';

void main() {
  test(
    'T9.1 · toFirestore: kolom + payload map, epoch ms, TANPA payloadState (R1)',
    () {
      final m = splitRata(
        updatedAt: DateTime.fromMillisecondsSinceEpoch(1790000000000),
      );
      final f = m.toFirestore();
      expect(f.keys.toSet(), {
        'id',
        'title',
        'dayKey',
        'mode',
        'total',
        'myShare',
        'paidByMe',
        'payload',
        'createdAt',
        'updatedAt',
      });
      expect(f['payload'], isA<Map<String, dynamic>>());
      expect(f['dayKey'], 20260924);
      expect(
        f['updatedAt'],
        1790000000000,
      ); // nilai KOLOM, bukan waktu push (§6.5)
    },
  );

  test('T9.2 · fromFirestore round-trip → payloadState ok', () {
    final m = splitRata();
    final balik = SplitModel.fromFirestore('s1', m.toFirestore())!;
    expect(balik.payloadState, SplitPayloadState.ok);
    expect(balik.total, m.total);
    expect(jsonDecode(balik.payloadJson), jsonDecode(m.payloadJson));
  });

  test(
    'T9.3 · payload gagal codec → TETAP model, payloadState corrupt (E16)',
    () {
      final f = splitRata().toFirestore();
      ((f['payload'] as Map)['result'] as Map)['grandTotal'] =
          1; // invarian snapshot rusak
      expect(
        SplitModel.fromFirestore('s1', f)!.payloadState,
        SplitPayloadState.corrupt,
      );
    },
  );

  test('T9.4 · v asing → newerVersion', () {
    final f = splitRata().toFirestore();
    (f['payload'] as Map)['v'] = 2;
    expect(
      SplitModel.fromFirestore('s1', f)!.payloadState,
      SplitPayloadState.newerVersion,
    );
  });

  test('T9.5 · kolom bertipe salah → null (K5e: dilewati restore)', () {
    for (final mut in <void Function(Map<String, dynamic>)>[
      (f) => f['dayKey'] = '20260924',
      (f) => f['payload'] = 'teks',
      (f) => f['mode'] = 'x',
      (f) => f['total'] = 1.5,
      (f) => f['id'] = 'lain',
      (f) => f['createdAt'] = '2026',
      (f) => f.remove('paidByMe'),
      (f) => f['dayKey'] = 20260231, // V20 — bukan tanggal kalender
    ]) {
      final f = splitRata().toFirestore();
      mut(f);
      expect(SplitModel.fromFirestore('s1', f), isNull);
    }
  });

  test('T9.6 · decodePayload: JSON rusak → corrupt, tanpa melempar', () {
    final m = splitRata();
    final rusak = SplitModel(
      id: m.id,
      title: m.title,
      dayKey: m.dayKey,
      mode: m.mode,
      total: m.total,
      myShare: m.myShare,
      paidByMe: m.paidByMe,
      payloadJson: '{bukan json',
      payloadState: SplitPayloadState.ok,
      createdAt: m.createdAt,
      updatedAt: m.updatedAt,
    );
    expect(rusak.decodePayload(), isA<SplitDecodeCorrupt>());
  });

  // ── Tambahan hasil sabotase: mutan konjungsi/pemetaan yang lolos dari T9.1–T9.6 ──

  test(
    'T9.S1 · fromFirestore: title/myShare/updatedAt bertipe salah → null (satu syarat per kasus)',
    () {
      for (final mut in <void Function(Map<String, dynamic>)>[
        (f) => f['title'] = 7,
        (f) => f['myShare'] = '30000',
        (f) => f['updatedAt'] = '2026',
      ]) {
        final f = splitRata().toFirestore();
        mut(f);
        expect(SplitModel.fromFirestore('s1', f), isNull);
      }
    },
  );

  test(
    'T9.S2 · round-trip toFirestore→fromFirestore identik, createdAt ≠ updatedAt',
    () {
      final m = splitRata(
        createdAt: DateTime.fromMillisecondsSinceEpoch(1790000000000),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(1790003600000),
      );
      expect(SplitModel.fromFirestore('s1', m.toFirestore()), m);
    },
  );

  test(
    'T9.S3 · toHeader memetakan tiap kolom (total ≠ myShare, createdAt ≠ updatedAt)',
    () {
      final m = splitRata(
        createdAt: DateTime(2026, 9, 24, 12),
        updatedAt: DateTime(2026, 9, 25, 8),
      );
      expect(
        m.toHeader(isRecorded: true),
        SplitHeader(
          id: 's1',
          title: 'Warung',
          dayKey: 20260924,
          mode: SplitMode.equal,
          total: 90000,
          myShare: 30000,
          paidByMe: true,
          payloadState: SplitPayloadState.ok,
          isRecorded: true,
          createdAt: DateTime(2026, 9, 24, 12),
          updatedAt: DateTime(2026, 9, 25, 8),
        ),
      );
      expect(m.toHeader(isRecorded: false).isRecorded, isFalse);
    },
  );

  test(
    'T9.S4 · decodePayload: payload sah → SplitDecodeOk (kolom diteruskan ke codec)',
    () {
      final hasil = splitRata().decodePayload();
      expect(hasil, isA<SplitDecodeOk>());
      expect((hasil as SplitDecodeOk).payload.result.grandTotal, 90000);
    },
  );
}
