import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_invalid_reason.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_name_issue.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';

const _aku = SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true);
const _akuTalangi = SplitParticipant(
  id: 'p1',
  name: '',
  isMe: true,
  sharing: false,
);
const _raka = SplitParticipant(
  id: 'p2',
  name: 'Raka',
  isMe: false,
  sharing: true,
);
const _sinta = SplitParticipant(
  id: 'p3',
  name: 'Sinta',
  isMe: false,
  sharing: true,
);

const _warung = SplitDraft(
  mode: SplitMode.itemized,
  participants: [_aku, _raka, _sinta],
  payerId: 'p1',
  items: [
    SplitItem(id: 'i1', name: 'ayam bakar', amount: 40000, assignees: ['p2']),
    SplitItem(id: 'i2', name: 'nasi goreng', amount: 27000, assignees: ['p1']),
    SplitItem(
      id: 'i3',
      name: 'es teh',
      amount: 9000,
      assignees: ['p1', 'p2', 'p3'],
    ),
    SplitItem(id: 'i4', name: 'kerupuk', amount: 8000, assignees: ['p3']),
  ],
  taxBp: 1100,
  serviceBp: 500,
);

SplitDraft _rata(
  int total, {
  List<SplitParticipant> orang = const [_aku, _raka, _sinta],
}) => SplitDraft(
  mode: SplitMode.equal,
  participants: orang,
  payerId: 'p1',
  equalTotal: total,
);

List<SplitInvalidReason> _alasan(SplitDraft d, {Set<String> self = const {}}) =>
    SplitCalculator.compute(d, selfNameKeys: self).invalidReasons;

SplitItem _seratusJuta(String id, List<String> ass) =>
    SplitItem(id: id, name: id, amount: 100000000, assignees: ass);

void main() {
  group('hasil sah', () {
    test('T4.1 · contoh §5.1: 97.902, bagian 50.116 / 12.820 / 34.966', () {
      final r = SplitCalculator.compute(_warung);
      expect(r.isValid, isTrue);
      expect(r.grandTotal, 97902);
      expect(r.helperTotal, 97902);
      expect(r.subtotal, 84000);
      expect(r.shares, {'p1': 34966, 'p2': 50116, 'p3': 12820});
      expect(r.myShare, 34966);
    });

    test('T4.2 · override 97.440 dipakai apa adanya', () {
      final r = SplitCalculator.compute(_warung.copyWith(totalOverride: 97440));
      expect(r.grandTotal, 97440);
      expect(r.helperTotal, 97902);
      expect(r.shares, {'p1': 34800, 'p2': 49880, 'p3': 12760});
    });

    test('T4.3 · Rata 100.000/3', () {
      final r = SplitCalculator.compute(_rata(100000));
      expect(r.shares, {'p1': 33334, 'p2': 33333, 'p3': 33333});
      expect(r.helperTotal, isNull);
    });

    test(
      'T4.4 · Aku membayar tanpa menanggung → myShare tepat 0, tanpa kunci (E20)',
      () {
        final r = SplitCalculator.compute(
          _rata(100000, orang: const [_akuTalangi, _raka, _sinta]),
        );
        expect(r.isValid, isTrue);
        expect(r.myShare, 0);
        expect(r.shares.containsKey('p1'), isFalse);
        expect(r.shares, {'p2': 50000, 'p3': 50000});
      },
    );
  });

  group('alasan tunggal (R6)', () {
    test('T4.5 · tooFewPeople', () {
      expect(_alasan(_rata(10000, orang: const [_aku])), [
        SplitInvalidReason.tooFewPeople,
      ]);
    });
    test('T4.6 · noSharer', () {
      expect(
        _alasan(
          const SplitDraft(
            mode: SplitMode.equal,
            participants: [_akuTalangi],
            payerId: 'p1',
            equalTotal: 10000,
          ),
        ),
        [SplitInvalidReason.tooFewPeople, SplitInvalidReason.noSharer],
      );
    });
    test('T4.7 · duplicateName — sesama teman, case-insensitive + trim', () {
      final d = _rata(
        30000,
        orang: const [
          _aku,
          _raka,
          SplitParticipant(
            id: 'p3',
            name: ' raka ',
            isMe: false,
            sharing: true,
          ),
        ],
      );
      final r = SplitCalculator.compute(d);
      expect(r.invalidReasons, [SplitInvalidReason.duplicateName]);
      expect(r.nameIssues, const [
        SplitNameIssue('p3', SplitNameIssueKind.duplicate),
      ]);
    });
    test(
      'T4.8 · sama dengan displayName / "Aku" / "Me" → sameAsYou (N6, C5)',
      () {
        for (final nama in ['Devano', 'aku', 'ME']) {
          final d = _rata(
            20000,
            orang: [
              _aku,
              SplitParticipant(
                id: 'p2',
                name: nama,
                isMe: false,
                sharing: true,
              ),
            ],
          );
          final r = SplitCalculator.compute(
            d,
            selfNameKeys: SplitCalculator.selfNameKeysFor('Devano'),
          );
          expect(r.nameIssues, [
            const SplitNameIssue('p2', SplitNameIssueKind.sameAsYou),
          ], reason: nama);
        }
      },
    );
    test(
      'T4.9 · selfNameKeysFor(null/kosong) hanya berisi terjemahan splitMe',
      () {
        expect(SplitCalculator.selfNameKeysFor(null), {'aku', 'me'});
        expect(SplitCalculator.selfNameKeysFor('  '), {'aku', 'me'});
        expect(SplitCalculator.selfNameKeysFor(' Devano '), {
          'aku',
          'me',
          'devano',
        });
      },
    );
    test('T4.10 · emptyItems', () {
      // Tanpa item, subtotal 0 → total 0: kedua alasan menyala bersama.
      expect(_alasan(_warung.copyWith(items: const [])), [
        SplitInvalidReason.emptyItems,
        SplitInvalidReason.totalNotPositive,
      ]);
    });
    test('T4.11 · unassignedItem — daftar id item tanpa penerima', () {
      final r = SplitCalculator.compute(
        _warung.copyWith(
          items: [
            ..._warung.items,
            const SplitItem(
              id: 'i5',
              name: 'parkir',
              amount: 2000,
              assignees: [],
            ),
          ],
        ),
      );
      expect(r.invalidReasons, [SplitInvalidReason.unassignedItem]);
      expect(r.unassignedItemIds, {'i5'});
    });
    test('T4.12 · sharerWithoutItem (L1) — Sinta tak ikut item apa pun', () {
      final r = SplitCalculator.compute(
        _warung.copyWith(
          items: const [
            SplitItem(
              id: 'i1',
              name: 'ayam bakar',
              amount: 40000,
              assignees: ['p2'],
            ),
            SplitItem(
              id: 'i2',
              name: 'nasi goreng',
              amount: 27000,
              assignees: ['p1'],
            ),
            SplitItem(
              id: 'i3',
              name: 'es teh',
              amount: 9000,
              assignees: ['p1', 'p2'],
            ),
          ],
        ),
      );
      expect(r.invalidReasons, [SplitInvalidReason.sharerWithoutItem]);
      expect(r.sharersWithoutItem, ['p3']);
    });
    test('T4.13 · itemAmountOutOfRange (0 dan 100.000.001)', () {
      for (final amt in [0, 100000001]) {
        expect(
          _alasan(
            _warung.copyWith(
              items: [
                ..._warung.items,
                SplitItem(
                  id: 'i5',
                  name: 'x',
                  amount: amt,
                  assignees: const ['p1'],
                ),
              ],
            ),
          ),
          [SplitInvalidReason.itemAmountOutOfRange],
          reason: '$amt',
        );
      }
    });
    test('T4.14 · bp 4000 sah; 4001 → taxOutOfRange / serviceOutOfRange', () {
      expect(_alasan(_warung.copyWith(taxBp: 4000, serviceBp: 4000)), isEmpty);
      expect(_alasan(_warung.copyWith(taxBp: 4001)), [
        SplitInvalidReason.taxOutOfRange,
      ]);
      expect(_alasan(_warung.copyWith(serviceBp: 4001)), [
        SplitInvalidReason.serviceOutOfRange,
      ]);
    });
    test('T4.15 · discountTooLarge: diskon ≥ subtotal + service (E3)', () {
      // subtotal 84.000 + service 4.200 = 88.200. Tiga penanggung → total
      // harus ≥ 3, jadi diskon sah terbesar adalah 88.197 (total 3).
      expect(_alasan(_warung.copyWith(discount: 88197)), isEmpty);
      // 88.199 belum "terlalu besar" (< 88.200) sehingga hanya total 1 < 3
      // penanggung yang jatuh; ini mengunci batas `>=` pada diskon.
      expect(_alasan(_warung.copyWith(discount: 88199)), [
        SplitInvalidReason.totalBelowSharers,
      ]);
      // Tepat di batas: diskon ≥ 88.200 → discountTooLarge, total 0.
      expect(_alasan(_warung.copyWith(discount: 88200)), [
        SplitInvalidReason.discountTooLarge,
        SplitInvalidReason.totalNotPositive,
      ]);
    });
    test('T4.16 · subtotalTooLarge: 10⁹ + 1', () {
      final d = _warung.copyWith(
        items: [
          _seratusJuta('a', const ['p1', 'p2', 'p3']),
          for (final id in ['b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j'])
            _seratusJuta(id, const ['p1']),
          const SplitItem(id: 'k', name: 'k', amount: 1, assignees: ['p1']),
        ],
        taxBp: 0,
        serviceBp: 0,
        totalOverride: 1000000000,
      );
      expect(_alasan(d), [SplitInvalidReason.subtotalTooLarge]);
    });
    test(
      'T4.17 · totalNotPositive: Rata total 0 / null — TANPA totalBelowSharers',
      () {
        expect(_alasan(_rata(0)), [SplitInvalidReason.totalNotPositive]);
        expect(
          _alasan(
            const SplitDraft(
              mode: SplitMode.equal,
              participants: [_aku, _raka],
              payerId: 'p1',
            ),
          ),
          [SplitInvalidReason.totalNotPositive],
        );
      },
    );
    test(
      'T4.18 · totalBelowSharers (L3): Rata 2/3 invalid, 3/3 sah; override < penanggung',
      () {
        expect(_alasan(_rata(2)), [SplitInvalidReason.totalBelowSharers]);
        expect(_alasan(_rata(3)), isEmpty);
        expect(_alasan(_warung.copyWith(totalOverride: 2)), [
          SplitInvalidReason.totalBelowSharers,
        ]);
      },
    );
    test(
      'T4.19 · totalTooLarge: pajak 40% + service 40% atas subtotal 10⁹ (bukan overflow)',
      () {
        final d = _warung.copyWith(
          items: [
            for (var i = 0; i < 10; i++)
              _seratusJuta('x$i', const ['p1', 'p2', 'p3']),
          ],
          taxBp: 4000,
          serviceBp: 4000,
        );
        final r = SplitCalculator.compute(d);
        expect(r.helperTotal, 1960000000);
        expect(r.invalidReasons, [SplitInvalidReason.totalTooLarge]);
      },
    );
    test(
      'T4.34 · discountTooLarge: diskon negatif -1 ditolak (sisi bawah)',
      () {
        // Dasar jadi 88.201 → grand 97.903 tanpa alasan lain; satu-satunya
        // penolak adalah cabang `d.discount < 0`.
        expect(_alasan(_warung.copyWith(discount: -1)), [
          SplitInvalidReason.discountTooLarge,
        ]);
      },
    );
    test('T4.35 · taxOutOfRange: taxBp negatif -1 ditolak (sisi bawah)', () {
      expect(_alasan(_warung.copyWith(taxBp: -1)), [
        SplitInvalidReason.taxOutOfRange,
      ]);
    });
    test(
      'T4.36 · serviceOutOfRange: serviceBp negatif -1 ditolak (sisi bawah)',
      () {
        expect(_alasan(_warung.copyWith(serviceBp: -1)), [
          SplitInvalidReason.serviceOutOfRange,
        ]);
      },
    );
    test(
      'T4.37 · grandTotal dijepit ke 0 saat helper negatif (diskon jauh di atas dasar)',
      () {
        // Dasar 88.200 − 200.000 = −111.800 dikembalikan apa adanya oleh
        // helper; hasil tak sah tidak boleh membocorkan total negatif.
        final r = SplitCalculator.compute(_warung.copyWith(discount: 200000));
        expect(r.helperTotal, -111800);
        expect(r.grandTotal, 0);
        expect(r.invalidReasons, [
          SplitInvalidReason.discountTooLarge,
          SplitInvalidReason.totalNotPositive,
        ]);
      },
    );
    test(
      'T4.42 · M1: Aku menalangi (3 orang, 2 penanggung) — total dibanding jumlah PENANGGUNG, bukan jumlah orang',
      () {
        const orang = [_akuTalangi, _raka, _sinta];
        // 2 ≥ 2 penanggung (padahal 2 < 3 orang) → sah, tiap penanggung Rp 1.
        expect(_alasan(_rata(2, orang: orang)), isEmpty);
        final sah = SplitCalculator.compute(_rata(2, orang: orang));
        expect(sah.shares, {'p2': 1, 'p3': 1});
        expect(sah.myShare, 0);
        // 1 < 2 penanggung → totalBelowSharers.
        expect(_alasan(_rata(1, orang: orang)), [
          SplitInvalidReason.totalBelowSharers,
        ]);
      },
    );
  });

  group('presedensi & irisan', () {
    test('T4.20 · alasan selalu terurut prioritas (enam alasan sekaligus)', () {
      final r = SplitCalculator.compute(
        const SplitDraft(
          mode: SplitMode.itemized,
          participants: [
            _aku,
            SplitParticipant(id: 'p2', name: 'aku', isMe: false, sharing: true),
          ],
          payerId: 'p1',
          items: [SplitItem(id: 'i1', name: 'x', amount: 0, assignees: [])],
          taxBp: 5000,
        ),
        selfNameKeys: const {'aku', 'me'},
      );
      expect(r.invalidReasons, const [
        SplitInvalidReason.duplicateName,
        SplitInvalidReason.unassignedItem,
        SplitInvalidReason.sharerWithoutItem,
        SplitInvalidReason.itemAmountOutOfRange,
        SplitInvalidReason.taxOutOfRange,
        SplitInvalidReason.totalNotPositive,
      ]);
    });
    test(
      'T4.21 · irisan unassignedItem + sharerWithoutItem → keduanya, unassigned dulu',
      () {
        final r = SplitCalculator.compute(
          _warung.copyWith(
            items: const [
              SplitItem(
                id: 'i1',
                name: 'ayam',
                amount: 40000,
                assignees: ['p1', 'p2'],
              ),
              SplitItem(id: 'i2', name: 'parkir', amount: 2000, assignees: []),
            ],
          ),
        );
        expect(r.invalidReasons, [
          SplitInvalidReason.unassignedItem,
          SplitInvalidReason.sharerWithoutItem,
        ]);
      },
    );
    test(
      'T4.22 · override aktif: helper TIDAK dievaluasi (taxBp 5000 + diskon raksasa)',
      () {
        expect(
          _alasan(
            _warung.copyWith(
              taxBp: 5000,
              discount: 99999999,
              totalOverride: 97440,
            ),
          ),
          isEmpty,
        );
      },
    );
    test('T4.23 · Rata: helper & alasan Per item tak dievaluasi', () {
      expect(
        _alasan(_rata(90000).copyWith(taxBp: 9999, discount: 99999999)),
        isEmpty,
      );
    });
    test('T4.24 · emptyItems TANPA sharerWithoutItem (P11)', () {
      expect(_alasan(_warung.copyWith(items: const [])), [
        SplitInvalidReason.emptyItems,
        SplitInvalidReason.totalNotPositive,
      ]);
    });
    test(
      'T4.25 · irisan discountTooLarge + totalNotPositive → keduanya, diskon dulu',
      () {
        expect(_alasan(_warung.copyWith(discount: 200000)), [
          SplitInvalidReason.discountTooLarge,
          SplitInvalidReason.totalNotPositive,
        ]);
      },
    );
    test('T4.26 · draft tak sah → shares kosong, myShare 0 (P12)', () {
      final r = SplitCalculator.compute(_rata(2));
      expect(r.shares, isEmpty);
      expect(r.myShare, 0);
    });
  });

  group('normalize (S-B3, S-B4, P13)', () {
    test('T4.27 · override == hitungBantu → null; berbeda → dipertahankan', () {
      expect(
        SplitCalculator.normalize(
          _warung.copyWith(totalOverride: 97902),
        ).totalOverride,
        isNull,
      );
      expect(
        SplitCalculator.normalize(
          _warung.copyWith(totalOverride: 97440),
        ).totalOverride,
        97440,
      );
    });
    test('T4.28 · Rata: items, helper, override dikosongkan', () {
      final n = SplitCalculator.normalize(
        _warung.copyWith(mode: SplitMode.equal, equalTotal: 90000),
      );
      expect(n.items, isEmpty);
      expect([n.taxBp, n.serviceBp, n.discount], [0, 0, 0]);
      expect(n.totalOverride, isNull);
      expect(n.equalTotal, 90000);
    });
    test('T4.29 · Per item: equalTotal dikosongkan', () {
      expect(
        SplitCalculator.normalize(_warung.copyWith(equalTotal: 5)).equalTotal,
        isNull,
      );
    });
    test(
      'T4.30 · P13: override aktif + bp di luar 0..4000 → 0; di dalam rentang dipertahankan',
      () {
        final n = SplitCalculator.normalize(
          _warung.copyWith(taxBp: 5000, serviceBp: 500, totalOverride: 97440),
        );
        expect(n.taxBp, 0);
        expect(n.serviceBp, 500);
        expect(n.totalOverride, 97440);
      },
    );
    test(
      'T4.38 · P13 cermin: override aktif + serviceBp di luar rentang → 0; taxBp di dalam rentang dipertahankan',
      () {
        final n = SplitCalculator.normalize(
          _warung.copyWith(taxBp: 500, serviceBp: 5000, totalOverride: 97440),
        );
        expect(n.taxBp, 500);
        expect(n.serviceBp, 0);
        expect(n.totalOverride, 97440);
      },
    );
    test(
      'T4.39 · P13 hanya bila override aktif: tanpa override, bp di luar rentang DIPERTAHANKAN',
      () {
        // Tanpa override, helper dinilai `compute` (taxOutOfRange/
        // serviceOutOfRange); normalize tak boleh menutupi dengan mengenolkan.
        final n = SplitCalculator.normalize(
          _warung.copyWith(taxBp: 5000, serviceBp: 5000),
        );
        expect(n.taxBp, 5000);
        expect(n.serviceBp, 5000);
        expect(n.totalOverride, isNull);
      },
    );
    test('T4.40 · Rata: diskon yang tertinggal dikosongkan', () {
      final n = SplitCalculator.normalize(
        _warung.copyWith(
          mode: SplitMode.equal,
          equalTotal: 90000,
          discount: 5000,
        ),
      );
      expect(n.discount, 0);
      expect(n.equalTotal, 90000);
    });
    test('T4.41 · Rata: override yang tertinggal dikosongkan', () {
      final n = SplitCalculator.normalize(
        _warung.copyWith(
          mode: SplitMode.equal,
          equalTotal: 90000,
          totalOverride: 97440,
        ),
      );
      expect(n.totalOverride, isNull);
      expect(n.equalTotal, 90000);
    });
    test(
      'T4.43 · I2 (S-B4 × P13): override == helper + bp di luar rentang → override DIPERTAHANKAN, bp jadi 0, tetap sah',
      () {
        // taxBp 5000 di luar 0..4000; helper = (84.000 + 4.200) × 1,5 = 132.300.
        final d = _warung.copyWith(taxBp: 5000, totalOverride: 132300);
        expect(
          SplitCalculator.hitungBantu(
            subtotal: 84000,
            taxBp: 5000,
            serviceBp: 500,
            discount: 0,
          ),
          132300,
        );
        // Mentah: override aktif → helper tak dinilai → sah.
        final mentah = SplitCalculator.compute(d);
        expect(mentah.invalidReasons, isEmpty);
        expect(mentah.grandTotal, 132300);
        // Ternormalisasi: total yang dilihat pengguna tetap, bp aman utk rules.
        final n = SplitCalculator.normalize(d);
        expect(n.totalOverride, 132300);
        expect(n.taxBp, 0);
        expect(n.serviceBp, 500); // dalam rentang → tak disentuh
        final hasil = SplitCalculator.compute(n);
        expect(hasil.invalidReasons, isEmpty);
        expect(hasil.grandTotal, 132300);
        expect(hasil.shares, mentah.shares);
        // Bp dalam rentang: override yang berlebih tetap dibuang.
        final biasa = SplitCalculator.normalize(
          _warung.copyWith(totalOverride: 97902),
        );
        expect([biasa.totalOverride, biasa.taxBp], [null, 1100]);
      },
    );
  });

  test(
    'I2 · properti: sah menurut editor ⇔ sah menurut writer; total & bagianku sama (5.000 draft acak)',
    () {
      final r = Random(20261224);
      var luarSama = 0, sah = 0, taksah = 0;
      for (var i = 0; i < 5000; i++) {
        final items = [
          for (var k = 0; k < 1 + r.nextInt(4); k++)
            SplitItem(
              id: 'i$k',
              name: 'x',
              amount: 1 + r.nextInt(100000),
              // Termasuk item yang belum ditugaskan (tak sah di dua sisi).
              assignees: [
                for (final p in ['p1', 'p2'])
                  if (r.nextInt(5) > 0) p,
              ],
            ),
        ];
        final dasar = SplitDraft(
          mode: SplitMode.itemized,
          participants: const [_aku, _raka],
          payerId: r.nextBool() ? 'p1' : 'p2',
          items: items,
          taxBp: r.nextInt(10001),
          serviceBp: r.nextInt(10001),
          discount: r.nextInt(3) == 0 ? r.nextInt(200000) : 0,
        );
        final bantu = SplitCalculator.compute(dasar).helperTotal!;
        final jenis = r.nextInt(3); // null / = hitungan / ≠ hitungan
        final d = dasar.copyWith(
          totalOverride: switch (jenis) {
            0 => null,
            1 => bantu,
            _ => bantu + 1 + r.nextInt(5000),
          },
        );
        final editor = SplitCalculator.compute(d);
        final writer = SplitCalculator.compute(SplitCalculator.normalize(d));
        expect(writer.isValid, editor.isValid, reason: '#$i $d');
        expect(writer.grandTotal, editor.grandTotal, reason: '#$i $d');
        expect(writer.myShare, editor.myShare, reason: '#$i $d');
        editor.isValid ? sah++ : taksah++;
        if (jenis == 1 && editor.isValid && !SplitCalculator.helperBpValid(d)) {
          luarSama++;
        }
      }
      // Pembangkit benar-benar menyentuh kasus I2 dan kedua sisi.
      expect([luarSama, sah, taksah], everyElement(greaterThan(100)));
    },
  );

  group('V6 — kalkulator total terhadap assignee non-penanggung', () {
    test(
      'T4.31 · Aku tak menanggung tetapi masih di assignees → bukan penerima; tanpa assert; Σ tetap',
      () {
        final r = SplitCalculator.compute(
          const SplitDraft(
            mode: SplitMode.itemized,
            participants: [_akuTalangi, _raka, _sinta],
            payerId: 'p1',
            items: [
              SplitItem(
                id: 'i0',
                name: 'nasi',
                amount: 30000,
                assignees: ['p1', 'p2'],
              ),
              SplitItem(
                id: 'i1',
                name: 'teh',
                amount: 10000,
                assignees: ['p3'],
              ),
            ],
          ),
        );
        expect(r.isValid, isTrue);
        expect(r.shares, {'p2': 30000, 'p3': 10000});
        expect(r.shares.values.fold(0, (a, b) => a + b), r.grandTotal);
      },
    );

    test(
      'T4.32 · item yang hanya "ditanggung" non-penanggung / id asing → unassignedItem',
      () {
        final r = SplitCalculator.compute(
          const SplitDraft(
            mode: SplitMode.itemized,
            participants: [_akuTalangi, _raka],
            payerId: 'p1',
            items: [
              SplitItem(
                id: 'i0',
                name: 'nasi',
                amount: 30000,
                assignees: ['p2'],
              ),
              SplitItem(
                id: 'i1',
                name: 'teh',
                amount: 5000,
                assignees: ['p1', 'pX'],
              ),
            ],
          ),
        );
        expect(r.invalidReasons, [SplitInvalidReason.unassignedItem]);
        expect(r.unassignedItemIds, {'i1'});
      },
    );

    test(
      'T4.33 · normalize membersihkan assignees: duplikat, non-penanggung, id asing (urutan asli)',
      () {
        final n = SplitCalculator.normalize(
          const SplitDraft(
            mode: SplitMode.itemized,
            participants: [_akuTalangi, _raka, _sinta],
            payerId: 'p1',
            items: [
              SplitItem(
                id: 'i0',
                name: 'x',
                amount: 9000,
                assignees: ['p3', 'p1', 'p3', 'pX', 'p2'],
              ),
            ],
          ),
        );
        expect(n.items.single.assignees, ['p3', 'p2']);
      },
    );
  });

  test(
    'T4.P2 · V6 properti: assignee acak berisi non-penanggung, id asing, duplikat → invarian tetap',
    () {
      final rnd = Random(20261013);
      for (var n = 0; n < 1500; n++) {
        final aku = SplitParticipant(
          id: 'p0',
          name: '',
          isMe: true,
          sharing: rnd.nextBool(),
        );
        final orang = [
          aku,
          for (var i = 1; i <= 1 + rnd.nextInt(10); i++)
            SplitParticipant(
              id: 'p$i',
              name: 'T$i',
              isMe: false,
              sharing: true,
            ),
        ];
        final penanggung = [
          for (final p in orang)
            if (p.sharing) p.id,
        ];
        final semuaId = [...orang.map((p) => p.id), 'asing'];
        final items = <SplitItem>[
          for (var i = 0; i < 1 + rnd.nextInt(8); i++)
            SplitItem(
              id: 'i$i',
              name: 'i$i',
              amount: 1 + rnd.nextInt(500000),
              assignees: [
                for (var k = 0; k < 1 + rnd.nextInt(5); k++)
                  semuaId[rnd.nextInt(semuaId.length)],
                penanggung[rnd.nextInt(
                  penanggung.length,
                )], // tiap item punya ≥ 1 penanggung
              ],
            ),
          for (final id in penanggung)
            SplitItem(
              id: 'x$id',
              name: 'x',
              amount: 1 + rnd.nextInt(9000),
              assignees: [id],
            ),
        ];
        final r = SplitCalculator.compute(
          SplitDraft(
            mode: SplitMode.itemized,
            participants: orang,
            payerId: orang[rnd.nextInt(orang.length)].id,
            items: items,
          ),
        );
        expect(r.isValid, isTrue, reason: 'iterasi $n: ${r.invalidReasons}');
        expect(
          r.shares.values.fold(0, (a, b) => a + b),
          r.grandTotal,
          reason: 'iterasi $n',
        );
        expect(r.shares.keys.toSet(), penanggung.toSet(), reason: 'iterasi $n');
        expect(
          r.shares.values.every((v) => v >= 0),
          isTrue,
          reason: 'iterasi $n',
        );
      }
    },
  );

  test(
    'T4.P · properti compute: invarian + tanpa bagian 0 di bawah syarat aman',
    () {
      final rnd = Random(424242);
      for (var n = 0; n < 1500; n++) {
        final jumlahTeman = 1 + rnd.nextInt(19);
        final aku = SplitParticipant(
          id: 'p0',
          name: '',
          isMe: true,
          sharing: rnd.nextInt(4) != 0,
        );
        final orang = [
          aku,
          for (var i = 1; i <= jumlahTeman; i++)
            SplitParticipant(
              id: 'p$i',
              name: 'T$i',
              isMe: false,
              sharing: true,
            ),
        ];
        final penanggung = [
          for (final p in orang)
            if (p.sharing) p.id,
        ];
        final payer = orang[rnd.nextInt(orang.length)].id;
        final items = <SplitItem>[];
        final jumlahItem = penanggung.length + rnd.nextInt(5);
        for (var i = 0; i < jumlahItem; i++) {
          final k = 1 + rnd.nextInt(penanggung.length);
          final ass = ([...penanggung]..shuffle(rnd)).take(k).toList();
          // Syarat "tanpa bagian 0": nominal ≥ jumlah penerima.
          items.add(
            SplitItem(
              id: 'i$i',
              name: 'i$i',
              amount: k + rnd.nextInt(2000000),
              assignees: ass,
            ),
          );
        }
        for (final id in penanggung) {
          if (!items.any((it) => it.assignees.contains(id))) {
            items.add(
              SplitItem(
                id: 'x$id',
                name: 'x',
                amount: 1 + rnd.nextInt(90000),
                assignees: [id],
              ),
            );
          }
        }
        final d = SplitDraft(
          mode: SplitMode.itemized,
          participants: orang,
          payerId: payer,
          items: items,
          taxBp: rnd.nextInt(4001),
          serviceBp: rnd.nextInt(4001),
        );
        final r = SplitCalculator.compute(d);
        expect(r.isValid, isTrue, reason: 'iterasi $n: ${r.invalidReasons}');
        expect(
          r.shares.values.fold(0, (a, b) => a + b),
          r.grandTotal,
          reason: 'iterasi $n',
        );
        expect(r.shares.keys.toSet(), penanggung.toSet(), reason: 'iterasi $n');
        if (!aku.sharing) {
          expect(r.shares.containsKey('p0'), isFalse, reason: 'iterasi $n');
        }
        // Tanpa override, diskon 0, nominal ≥ penerima → grand ≥ subtotal → tiap bagian ≥ 1.
        expect(
          r.shares.values.every((v) => v >= 1),
          isTrue,
          reason: 'iterasi $n',
        );
      }
    },
  );
}
