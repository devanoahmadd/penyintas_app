import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/data/models/split_payload_codec.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/split_constants.dart';

// Contoh payload §6.3 (Per item) — angka dikunci Task 3 (T3.10).
const _perItem = SplitPayload(
  draft: SplitDraft(
    mode: SplitMode.itemized,
    participants: [
      SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
      SplitParticipant(id: 'p2', name: 'Raka', isMe: false, sharing: true),
    ],
    payerId: 'p1',
    items: [
      SplitItem(
        id: 'i1',
        name: 'Nasi goreng',
        amount: 25000,
        assignees: ['p1'],
      ),
      SplitItem(id: 'i2', name: 'Es teh', amount: 5000, assignees: ['p2']),
    ],
    taxBp: 1100,
    serviceBp: 500,
  ),
  result: SplitSnapshot(
    cv: 1,
    grandTotal: 34965,
    shares: {'p1': 29138, 'p2': 5827},
    meName: 'Devano',
  ),
);
const _kolomPerItem = SplitColumns(
  mode: 'itemized',
  paidByMe: true,
  total: 34965,
  myShare: 29138,
);

const _rata = SplitPayload(
  draft: SplitDraft(
    mode: SplitMode.equal,
    participants: [
      SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true),
      SplitParticipant(id: 'p2', name: 'Raka', isMe: false, sharing: true),
      SplitParticipant(id: 'p3', name: 'Sinta', isMe: false, sharing: true),
    ],
    payerId: 'p1',
    equalTotal: 100000,
  ),
  result: SplitSnapshot(
    cv: 1,
    grandTotal: 100000,
    shares: {'p1': 33334, 'p2': 33333, 'p3': 33333},
    meName: null,
  ),
);
const _kolomRata = SplitColumns(
  mode: 'equal',
  paidByMe: true,
  total: 100000,
  myShare: 33334,
);

/// encode → JSON → decode: jalur nyata baris Drift (teks) dan Firestore (map).
Map<String, dynamic> _json(SplitPayload p) =>
    jsonDecode(jsonEncode(SplitPayloadCodec.encode(p))) as Map<String, dynamic>;

SplitDecodeResult _decodeMut(
  SplitPayload p,
  SplitColumns c,
  void Function(Map<String, dynamic> m) mut,
) {
  final m = _json(p);
  mut(m);
  return SplitPayloadCodec.decode(m, columns: c);
}

Map<String, dynamic> _p(Map<String, dynamic> m, int i) =>
    (m['participants'] as List)[i] as Map<String, dynamic>;
Map<String, dynamic> _it(Map<String, dynamic> m, int i) =>
    (m['items'] as List)[i] as Map<String, dynamic>;
Map<String, dynamic> _res(Map<String, dynamic> m) =>
    m['result'] as Map<String, dynamic>;

/// Alasan penolakan (string tetap, tanpa PII). Hasil bukan-corrupt → keterangan
/// yang membuat `expect` gagal dengan pesan jelas.
String _alasan(SplitDecodeResult r) => switch (r) {
  SplitDecodeCorrupt(:final reason) => reason,
  _ => 'bukan corrupt: ${r.runtimeType}',
};

void main() {
  group('round-trip', () {
    test('T5.1 · Per item (dengan result) utuh', () {
      final r = SplitPayloadCodec.decode(
        _json(_perItem),
        columns: _kolomPerItem,
      );
      expect(r, isA<SplitDecodeOk>());
      expect((r as SplitDecodeOk).payload, _perItem);
      expect(r.state, SplitPayloadState.ok);
    });
    test('T5.2 · Rata utuh; kunci nullable selalu ada', () {
      final m = _json(_rata);
      expect(m.containsKey('totalOverride'), isTrue);
      expect(m['totalOverride'], isNull);
      expect(_res(m).containsKey('meName'), isTrue);
      final r = SplitPayloadCodec.decode(m, columns: _kolomRata);
      expect((r as SplitDecodeOk).payload, _rata);
    });
    test(
      'T5.3 · Aku menalangi (sharing false, pembayar) sah: myShare kolom 0',
      () {
        const p = SplitPayload(
          draft: SplitDraft(
            mode: SplitMode.equal,
            participants: [
              SplitParticipant(id: 'p1', name: '', isMe: true, sharing: false),
              SplitParticipant(
                id: 'p2',
                name: 'Raka',
                isMe: false,
                sharing: true,
              ),
            ],
            payerId: 'p1',
            equalTotal: 50000,
          ),
          result: SplitSnapshot(
            cv: 1,
            grandTotal: 50000,
            shares: {'p2': 50000},
            meName: 'Devano',
          ),
        );
        final r = SplitPayloadCodec.decode(
          _json(p),
          columns: const SplitColumns(
            mode: 'equal',
            paidByMe: true,
            total: 50000,
            myShare: 0,
          ),
        );
        expect(r, isA<SplitDecodeOk>());
      },
    );
    test('T5.4 · override aktif sah bila grandTotal == override', () {
      final m = _json(_perItem);
      m['totalOverride'] = 35000;
      _res(m)['grandTotal'] = 35000;
      _res(m)['shares'] = {'p1': 29167, 'p2': 5833};
      final r = SplitPayloadCodec.decode(
        m,
        columns: const SplitColumns(
          mode: 'itemized',
          paidByMe: true,
          total: 35000,
          myShare: 29167,
        ),
      );
      expect(r, isA<SplitDecodeOk>());
    });
    test('T5.5 · meName 80 grapheme diterima', () {
      expect(
        _decodeMut(
          _perItem,
          _kolomPerItem,
          (m) => _res(m)['meName'] = 'a' * 80,
        ),
        isA<SplitDecodeOk>(),
      );
    });
  });

  group('versi lebih baru (S-D5, S-F3)', () {
    test('T5.6 · v = 2 → newerVersion', () {
      expect(
        _decodeMut(_perItem, _kolomPerItem, (m) => m['v'] = 2).state,
        SplitPayloadState.newerVersion,
      );
    });
    test('T5.7 · currency USD → newerVersion, bukan rusak', () {
      expect(
        _decodeMut(_perItem, _kolomPerItem, (m) => m['currency'] = 'USD').state,
        SplitPayloadState.newerVersion,
      );
    });
  });

  group('rusak (E16) — satu kasus per aturan', () {
    // Nomor T5.8 … T5.43 = urutan peta ini. Kasus baru → tambahkan di AKHIR.
    final kasus =
        <
          String,
          (SplitPayload, SplitColumns, void Function(Map<String, dynamic>))
        >{
          'v = 0': (_perItem, _kolomPerItem, (m) => m['v'] = 0),
          'v bukan int': (_perItem, _kolomPerItem, (m) => m['v'] = '1'),
          'payerId asing': (
            _perItem,
            _kolomPerItem,
            (m) => m['payerId'] = 'pX',
          ),
          'dua isMe': (_perItem, _kolomPerItem, (m) => _p(m, 1)['isMe'] = true),
          'name isMe tak kosong (C5)': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 0)['name'] = 'Devano',
          ),
          'nama teman kosong (C5)': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 1)['name'] = '',
          ),
          'nama teman tak ter-trim': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 1)['name'] = ' Raka',
          ),
          'teman sharing false': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 1)['sharing'] = false,
          ),
          'nama teman 31 grapheme': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 1)['name'] = 'a' * 31,
          ),
          'nama teman 1 grapheme tapi 121 byte (C2 zalgo)': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 1)['name'] = 'a${'\u0301' * 60}',
          ),
          'id peserta ganda': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 1)['id'] = 'p1',
          ),
          'peserta 21': (
            _rata,
            _kolomRata,
            (m) {
              final l = m['participants'] as List;
              for (var i = 4; i <= 21; i++) {
                l.add({
                  'id': 'q$i',
                  'name': 'Q$i',
                  'isMe': false,
                  'sharing': true,
                });
              }
            },
          ),
          'assignees bukan penanggung': (
            _perItem,
            _kolomPerItem,
            (m) => _it(m, 0)['assignees'] = ['pX'],
          ),
          'assignees kosong': (
            _perItem,
            _kolomPerItem,
            (m) => _it(m, 1)['assignees'] = <String>[],
          ),
          'penanggung tanpa item (L1)': (
            _perItem,
            _kolomPerItem,
            (m) => _it(m, 1)['assignees'] = ['p1'],
          ),
          'nominal item 0': (
            _perItem,
            _kolomPerItem,
            (m) => _it(m, 0)['amount'] = 0,
          ),
          'nama item kosong (P17)': (
            _perItem,
            _kolomPerItem,
            (m) => _it(m, 0)['name'] = '',
          ),
          'taxBp 4001 (P13: selalu)': (
            _perItem,
            _kolomPerItem,
            (m) => m['taxBp'] = 4001,
          ),
          'Rata berisi taxBp': (_rata, _kolomRata, (m) => m['taxBp'] = 1100),
          'campuran: Rata berisi item': (
            _rata,
            _kolomRata,
            (m) => m['items'] = [
              {
                'id': 'i1',
                'name': 'x',
                'amount': 100000,
                'assignees': ['p1', 'p2', 'p3'],
              },
            ],
          ),
          'kolom mode itemized utk payload Rata (L4)': (
            _rata,
            const SplitColumns(
              mode: 'itemized',
              paidByMe: true,
              total: 100000,
              myShare: 33334,
            ),
            (_) {},
          ),
          'kolom paidByMe salah (L4)': (
            _perItem,
            const SplitColumns(
              mode: 'itemized',
              paidByMe: false,
              total: 34965,
              myShare: 29138,
            ),
            (_) {},
          ),
          'kunci totalOverride hilang': (
            _perItem,
            _kolomPerItem,
            (m) => m.remove('totalOverride'),
          ),
          'grandTotal < penanggung (L3)': (
            _perItem,
            const SplitColumns(
              mode: 'itemized',
              paidByMe: true,
              total: 1,
              myShare: 1,
            ),
            (m) {
              m['totalOverride'] = 1;
              _res(m)['grandTotal'] = 1;
              _res(m)['shares'] = {'p1': 1, 'p2': 0};
            },
          ),
          'share +1 (Σ ≠ grandTotal)': (
            _perItem,
            _kolomPerItem,
            (m) => (_res(m)['shares'] as Map)['p2'] = 5828,
          ),
          'kunci shares kurang': (
            _perItem,
            _kolomPerItem,
            (m) => (_res(m)['shares'] as Map).remove('p2'),
          ),
          'share negatif': (
            _rata,
            _kolomRata,
            (m) => _res(m)['shares'] = {'p1': 100001, 'p2': -1, 'p3': 0},
          ),
          'kolom total ≠ grandTotal': (
            _perItem,
            const SplitColumns(
              mode: 'itemized',
              paidByMe: true,
              total: 34966,
              myShare: 29138,
            ),
            (_) {},
          ),
          'kolom myShare ≠ shares[me]': (
            _perItem,
            const SplitColumns(
              mode: 'itemized',
              paidByMe: true,
              total: 34965,
              myShare: 0,
            ),
            (_) {},
          ),
          'meName 81 grapheme': (
            _perItem,
            _kolomPerItem,
            (m) => _res(m)['meName'] = 'a' * 81,
          ),
          'meName = nama teman (case-insensitive)': (
            _perItem,
            _kolomPerItem,
            (m) => _res(m)['meName'] = 'RAKA',
          ),
          'Rata: grandTotal ≠ equalTotal': (
            _rata,
            _kolomRata,
            (m) => m['equalTotal'] = 100001,
          ),
          'participants bukan list': (
            _perItem,
            _kolomPerItem,
            (m) => m['participants'] = 'x',
          ),
          // ── Rev 12 (V7) ──
          'nama teman berisi pengendali arah U+202E': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 1)['name'] = 'Raka\u202E',
          ),
          'nama teman berspasi ganda (tak bersih)': (
            _perItem,
            _kolomPerItem,
            (m) => _p(m, 1)['name'] = 'Raka  K',
          ),
          'nama item berisi lebar-nol U+200B': (
            _perItem,
            _kolomPerItem,
            (m) => _it(m, 0)['name'] = 'Nasi\u200Bgoreng',
          ),
        };
    var nomor = 8;
    for (final e in kasus.entries) {
      final id = 'T5.${nomor++}';
      test('$id · ${e.key} → corrupt', () {
        final (p, c, mut) = e.value;
        expect(
          _decodeMut(p, c, mut).state,
          SplitPayloadState.corrupt,
          reason: e.key,
        );
      });
    }
    test('T5.44 · raw bukan map → corrupt (tanpa melempar)', () {
      expect(
        SplitPayloadCodec.decode('teks', columns: _kolomPerItem).state,
        SplitPayloadState.corrupt,
      );
      expect(
        SplitPayloadCodec.decode(null, columns: _kolomPerItem).state,
        SplitPayloadState.corrupt,
      );
    });
  });

  test('T5.45 · debugDecodeCount bertambah tiap decode (R1)', () {
    final awal = SplitPayloadCodec.debugDecodeCount;
    SplitPayloadCodec.decode(_json(_rata), columns: _kolomRata);
    expect(SplitPayloadCodec.debugDecodeCount, awal + 1);
  });

  // ── Ronde perbaikan 1 ──
  // ID di luar peta `kasus` agar penomoran T5.8–T5.43 tak bergeser. Tiap test
  // meng-ASSERT alasan penolakan, jadi merah bila aturan yang dituju dihapus
  // walau cek lain masih menolak payload yang sama.
  group('penolakan yang dikunci alasannya (celah brief)', () {
    test('T5.46 · nol isMe → "isMe", tidak melempar', () {
      final r = _decodeMut(
        _perItem,
        _kolomPerItem,
        (m) => _p(m, 0)['isMe'] = false,
      );
      expect(_alasan(r), 'isMe');
    });
    test('T5.47 · diskon negatif (Per item, tanpa override) → corrupt', () {
      final r = _decodeMut(_perItem, _kolomPerItem, (m) => m['discount'] = -1);
      expect(_alasan(r), 'diskon negatif');
    });
    test('T5.48 · diskon negatif walau override aktif → corrupt', () {
      final r = _decodeMut(
        _perItem,
        const SplitColumns(
          mode: 'itemized',
          paidByMe: true,
          total: 35000,
          myShare: 29167,
        ),
        (m) {
          m['totalOverride'] = 35000;
          m['discount'] = -1;
          _res(m)['grandTotal'] = 35000;
          _res(m)['shares'] = {'p1': 29167, 'p2': 5833};
        },
      );
      expect(_alasan(r), 'diskon negatif');
    });
    for (final (nama, kunci, nilai) in [
      ('taxBp -1', 'taxBp', -1),
      ('serviceBp -1', 'serviceBp', -1),
      ('serviceBp 4001', 'serviceBp', 4001),
    ]) {
      test('T5.49 · $nama (P13: selalu) → corrupt', () {
        final r = _decodeMut(_perItem, _kolomPerItem, (m) => m[kunci] = nilai);
        expect(_alasan(r), 'bp');
      });
    }
    test('T5.50 · share raksasa yang membungkus int64 → corrupt', () {
      // 1 + MAX + MAX + 5 membungkus ke 4 == grandTotal; tanpa batas atas per
      // bagian, Σ shares lolos dan bagian teman ≈ 9,2 × 10^18 tampil.
      const maks = 9223372036854775807;
      final r = _decodeMut(
        _rata,
        const SplitColumns(mode: 'equal', paidByMe: true, total: 4, myShare: 1),
        (m) {
          (m['participants'] as List).add({
            'id': 'p4',
            'name': 'Dewi',
            'isMe': false,
            'sharing': true,
          });
          m['equalTotal'] = 4;
          _res(m)['grandTotal'] = 4;
          _res(m)['shares'] = {'p1': 1, 'p2': maks, 'p3': maks, 'p4': 5};
        },
      );
      expect(_alasan(r), 'share melebihi batas');
    });
    test('T5.51 · share tepat di batas atas (grandTotal 1e9) diterima', () {
      final r = _decodeMut(
        _rata,
        const SplitColumns(
          mode: 'equal',
          paidByMe: true,
          total: kSplitGrandTotalMax,
          myShare: 0,
        ),
        (m) {
          (m['participants'] as List).removeLast();
          _p(m, 0)['sharing'] = false;
          m['equalTotal'] = kSplitGrandTotalMax;
          _res(m)['grandTotal'] = kSplitGrandTotalMax;
          _res(m)['shares'] = {'p2': kSplitGrandTotalMax};
        },
      );
      expect(r, isA<SplitDecodeOk>());
    });
    test('T5.52 · grandTotal ≠ totalOverride (override aktif) → corrupt', () {
      final r = _decodeMut(
        _perItem,
        _kolomPerItem,
        (m) => m['totalOverride'] = 35000,
      );
      expect(_alasan(r), 'grandTotal ≠ override');
    });
    test('T5.53 · teman sharing false (hanya itu yang salah) → alasan', () {
      final r = _decodeMut(
        _rata,
        const SplitColumns(
          mode: 'equal',
          paidByMe: true,
          total: 100000,
          myShare: 50000,
        ),
        (m) {
          _p(m, 2)['sharing'] = false;
          _res(m)['shares'] = {'p1': 50000, 'p2': 50000};
        },
      );
      expect(_alasan(r), 'teman tak menanggung');
    });
    test('T5.54 · id peserta ganda (hanya itu yang salah) → alasan', () {
      final r = _decodeMut(
        _rata,
        const SplitColumns(
          mode: 'equal',
          paidByMe: true,
          total: 100000,
          myShare: 50000,
        ),
        (m) {
          _p(m, 2)['id'] = 'p2';
          _res(m)['shares'] = {'p1': 50000, 'p2': 50000};
        },
      );
      expect(_alasan(r), 'id peserta');
    });
    test(
      'T5.55 · item ber-assignees kosong (hanya itu yang salah) → alasan',
      () {
        final r = _decodeMut(
          _perItem,
          _kolomPerItem,
          (m) => (m['items'] as List).add({
            'id': 'i3',
            'name': 'Teh',
            'amount': 1000,
            'assignees': <String>[],
          }),
        );
        expect(_alasan(r), 'assignees');
      },
    );
    test(
      'T5.56 · assignee bukan penanggung (hanya itu yang salah) → alasan',
      () {
        final r = _decodeMut(
          _perItem,
          _kolomPerItem,
          (m) => _it(m, 0)['assignees'] = ['p1', 'pX'],
        );
        expect(_alasan(r), 'assignees');
      },
    );
    test('T5.57 · kunci shares kurang (Σ tetap cocok) → alasan', () {
      final r = _decodeMut(
        _perItem,
        const SplitColumns(
          mode: 'itemized',
          paidByMe: true,
          total: 34965,
          myShare: 34965,
        ),
        (m) => _res(m)['shares'] = {'p1': 34965},
      );
      expect(_alasan(r), 'kunci shares');
    });
    test('T5.58 · kunci shares asing (jumlah sama, Σ cocok) → alasan', () {
      final r = _decodeMut(
        _perItem,
        _kolomPerItem,
        (m) => _res(m)['shares'] = {'p1': 29138, 'pZ': 5827},
      );
      expect(_alasan(r), 'kunci shares');
    });
    test('T5.59 · share negatif (Σ tetap cocok) → alasan', () {
      final r = _decodeMut(
        _rata,
        _kolomRata,
        (m) => _res(m)['shares'] = {'p1': 33334, 'p2': -1, 'p3': 66667},
      );
      expect(_alasan(r), 'share negatif');
    });
  });
}
