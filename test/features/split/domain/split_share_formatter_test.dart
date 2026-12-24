import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/features/split/domain/entities/split_draft.dart';
import 'package:penyintas_app/features/split/domain/entities/split_header.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_mode.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload.dart';
import 'package:penyintas_app/features/split/domain/entities/split_payload_state.dart';
import 'package:penyintas_app/features/split/domain/entities/split_record.dart';
import 'package:penyintas_app/features/split/domain/entities/split_snapshot.dart';
import 'package:penyintas_app/features/split/domain/services/split_display_title.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_formatter.dart';
import 'package:penyintas_app/features/split/domain/services/split_share_strings.dart';
import 'package:penyintas_app/features/split/presentation/utils/l10n_split_share_strings.dart';

SplitShareStrings _s(String lang) {
  final raw =
      json.decode(File('assets/translations/$lang.json').readAsStringSync())
          as Map<String, dynamic>;
  return L10nSplitShareStrings(
    AppLocalizations(
      Locale(lang),
      raw.map((k, v) => MapEntry(k, v.toString())),
    ),
  );
}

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
const _bima = SplitParticipant(
  id: 'p4',
  name: 'Bima',
  isMe: false,
  sharing: true,
);

const _itemsWarung = [
  SplitItem(id: 'i1', name: 'ayam bakar', amount: 40000, assignees: ['p2']),
  SplitItem(id: 'i2', name: 'nasi goreng', amount: 27000, assignees: ['p1']),
  SplitItem(
    id: 'i3',
    name: 'es teh',
    amount: 9000,
    assignees: ['p1', 'p2', 'p3'],
  ),
  SplitItem(id: 'i4', name: 'kerupuk', amount: 8000, assignees: ['p3']),
];

const _duaItem = [
  SplitItem(id: 'i1', name: 'nasi', amount: 30000, assignees: ['p1']),
  SplitItem(id: 'i2', name: 'mie', amount: 20000, assignees: ['p2']),
];

SplitRecord _rec({
  String title = '',
  int dayKey = 20260924,
  required SplitDraft draft,
  required Map<String, int> shares,
  required int grandTotal,
  String? meName = 'Devano',
}) {
  return SplitRecord(
    header: SplitHeader(
      id: 's1',
      title: title,
      dayKey: dayKey,
      mode: draft.mode,
      total: grandTotal,
      myShare: shares[draft.me.id] ?? 0,
      paidByMe: draft.payerId == draft.me.id,
      payloadState: SplitPayloadState.ok,
      isRecorded: false,
      createdAt: DateTime(2026, 9, 24),
      updatedAt: DateTime(2026, 9, 24),
    ),
    payload: SplitPayload(
      draft: draft,
      result: SplitSnapshot(
        cv: 1,
        grandTotal: grandTotal,
        shares: shares,
        meName: meName,
      ),
    ),
  );
}

final _warung = _rec(
  title: 'Warung Bu Tini',
  draft: const SplitDraft(
    mode: SplitMode.itemized,
    participants: [_aku, _raka, _sinta],
    payerId: 'p1',
    items: _itemsWarung,
    taxBp: 1100,
    serviceBp: 500,
  ),
  shares: const {'p1': 34966, 'p2': 50116, 'p3': 12820},
  grandTotal: 97902,
);

SplitRecord _rataRec(
  List<SplitParticipant> orang,
  Map<String, int> shares,
  int total, {
  String title = '',
  int dayKey = 20260924,
}) => _rec(
  title: title,
  dayKey: dayKey,
  draft: SplitDraft(
    mode: SplitMode.equal,
    participants: orang,
    payerId: 'p1',
    equalTotal: total,
  ),
  shares: shares,
  grandTotal: total,
);

void main() {
  setUpAll(initializeDateFormatting);

  test('T6.5 · golden Per item ID (contoh §5.1; 24 Sep 2026 = Kamis, P14)', () {
    expect(SplitShareFormatter.format(split: _warung, s: _s('id')), '''
Warung Bu Tini · Kamis, 24 Sep 2026

Raka: Rp 50.116
ayam bakar, es teh (1/3)

Sinta: Rp 12.820
es teh (1/3), kerupuk

Devano: Rp 34.966 (yang bayar)
nasi goreng, es teh (1/3)

Total Rp 97.902
Termasuk PPN 11% dan service 5%, dibagi sesuai pesanan.''');
  });

  test('T6.6 · golden Per item EN', () {
    expect(SplitShareFormatter.format(split: _warung, s: _s('en')), '''
Warung Bu Tini · Thursday, Sep 24, 2026

Raka: Rp 50.116
ayam bakar, es teh (1/3)

Sinta: Rp 12.820
es teh (1/3), kerupuk

Devano: Rp 34.966 (paid)
nasi goreng, es teh (1/3)

Total Rp 97.902
Includes tax 11% and service 5%, split by order.''');
  });

  test(
    'T6.7 · golden Rata semua sama — tanpa baris pengecualian (ID; 25 Sep 2026 = Jumat)',
    () {
      final r = _rataRec(
        const [_aku, _raka, _sinta, _bima],
        const {'p1': 90000, 'p2': 90000, 'p3': 90000, 'p4': 90000},
        360000,
        title: 'Listrik kos September',
        dayKey: 20260925,
      );
      expect(SplitShareFormatter.format(split: r, s: _s('id')), '''
Listrik kos September · Jumat, 25 Sep 2026

Total Rp 360.000 dibagi 4 orang
Per orang Rp 90.000
Raka, Sinta, Bima, Devano (yang bayar)''');
    },
  );

  test(
    'T6.8 · Rata bersisa ke pembayar-penanggung → pengecualian eksplisit (L2) ID & EN; judul kosong → "Patungan" (V18)',
    () {
      final r = _rataRec(
        const [_aku, _raka, _sinta],
        const {'p1': 33334, 'p2': 33333, 'p3': 33333},
        100000,
      );
      expect(SplitShareFormatter.format(split: r, s: _s('id')), '''
Patungan · Kamis, 24 Sep 2026

Total Rp 100.000 dibagi 3 orang
Per orang Rp 33.333
Devano: Rp 33.334 (yang bayar)
Raka, Sinta, Devano (yang bayar)''');
      expect(SplitShareFormatter.format(split: r, s: _s('en')), '''
Split · Thursday, Sep 24, 2026

Total Rp 100.000 split 3 ways
Per person Rp 33.333
Devano: Rp 33.334 (paid)
Raka, Sinta, Devano (paid)''');
    },
  );

  test(
    'T6.9 · Rata pembayar tak menanggung → sisa ke penanggung pertama + "Dibayar dulu oleh"',
    () {
      final r = _rataRec(
        const [_akuTalangi, _raka, _sinta, _bima],
        const {'p2': 33334, 'p3': 33333, 'p4': 33333},
        100000,
      );
      expect(SplitShareFormatter.format(split: r, s: _s('id')), '''
Patungan · Kamis, 24 Sep 2026

Total Rp 100.000 dibagi 3 orang
Per orang Rp 33.333
Raka: Rp 33.334
Raka, Sinta, Bima
Dibayar dulu oleh Devano.''');
    },
  );

  test(
    'T6.10 · override dengan persen terisi → kalimat umum, tanpa persen',
    () {
      final r = _rec(
        title: 'Warung Bu Tini',
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [_aku, _raka, _sinta],
          payerId: 'p1',
          items: _itemsWarung,
          taxBp: 1100,
          serviceBp: 500,
          totalOverride: 97440,
        ),
        shares: const {'p1': 34800, 'p2': 49880, 'p3': 12760},
        grandTotal: 97440,
      );
      final baris = SplitShareFormatter.format(
        split: r,
        s: _s('id'),
      ).split('\n');
      expect(baris[baris.length - 2], 'Total Rp 97.440');
      expect(
        baris.last,
        'Termasuk pajak dan biaya lain sesuai struk, dibagi sesuai pesanan.',
      );
    },
  );

  test('T6.11 · hanya diskon → "Sudah dipotong diskon"', () {
    final r = _rec(
      draft: const SplitDraft(
        mode: SplitMode.itemized,
        participants: [_aku, _raka],
        payerId: 'p1',
        items: _duaItem,
        discount: 10000,
      ),
      shares: const {'p1': 24000, 'p2': 16000},
      grandTotal: 40000,
    );
    expect(SplitShareFormatter.format(split: r, s: _s('id')), '''
Patungan · Kamis, 24 Sep 2026

Raka: Rp 16.000
mie

Devano: Rp 24.000 (yang bayar)
nasi

Total Rp 40.000
Sudah dipotong diskon Rp 10.000, dibagi sesuai pesanan.''');
  });

  test('T6.12 · pajak + service + diskon, persen desimal per locale (N5)', () {
    final r = _rec(
      draft: const SplitDraft(
        mode: SplitMode.itemized,
        participants: [_aku, _raka],
        payerId: 'p1',
        items: _duaItem,
        taxBp: 1150,
        serviceBp: 500,
        discount: 10000,
      ),
      shares: const {'p1': 28433, 'p2': 18955},
      grandTotal: 47388,
    );
    expect(
      SplitShareFormatter.format(split: r, s: _s('id')).split('\n').last,
      'Termasuk PPN 11,5%, service 5%, dan diskon Rp 10.000, dibagi sesuai pesanan.',
    );
    expect(
      SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
      'Includes tax 11.5%, service 5%, and discount Rp 10.000, split by order.',
    );
  });

  test('T6.13 · tanpa komponen biaya → baris biaya dihilangkan', () {
    final r = _rec(
      draft: const SplitDraft(
        mode: SplitMode.itemized,
        participants: [_aku, _raka],
        payerId: 'p1',
        items: _duaItem,
      ),
      shares: const {'p1': 30000, 'p2': 20000},
      grandTotal: 50000,
    );
    expect(
      SplitShareFormatter.format(split: r, s: _s('id')).split('\n').last,
      'Total Rp 50.000',
    );
  });

  test(
    'T6.14 · Per item pembayar tak menanggung → tanpa baris nominal pembayar + penutup',
    () {
      final r = _rec(
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [_akuTalangi, _raka, _sinta],
          payerId: 'p1',
          items: [
            SplitItem(id: 'i1', name: 'ayam', amount: 20000, assignees: ['p2']),
            SplitItem(id: 'i2', name: 'soto', amount: 15000, assignees: ['p3']),
          ],
        ),
        shares: const {'p2': 20000, 'p3': 15000},
        grandTotal: 35000,
      );
      expect(SplitShareFormatter.format(split: r, s: _s('id')), '''
Patungan · Kamis, 24 Sep 2026

Raka: Rp 20.000
ayam

Sinta: Rp 15.000
soto

Total Rp 35.000
Dibayar dulu oleh Devano.''');
    },
  );

  test('T6.15 · meName null → "Aku" (ID) / "Me" (EN) (C5)', () {
    final r = _rec(
      draft: const SplitDraft(
        mode: SplitMode.equal,
        participants: [_aku, _raka],
        payerId: 'p1',
        equalTotal: 20000,
      ),
      shares: const {'p1': 10000, 'p2': 10000},
      grandTotal: 20000,
      meName: null,
    );
    expect(
      SplitShareFormatter.format(split: r, s: _s('id')).split('\n').last,
      'Raka, Aku (yang bayar)',
    );
    expect(
      SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
      'Raka, Me (paid)',
    );
  });

  test(
    'T6.16 · karakter format WA (* _ ~ `) dihapus dari nama, judul, item',
    () {
      final r = _rec(
        title: '*Promo* _akhir_ ~bulan~',
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [
            _aku,
            SplitParticipant(
              id: 'p2',
              name: 'Ra*ka',
              isMe: false,
              sharing: true,
            ),
          ],
          payerId: 'p1',
          items: [
            SplitItem(
              id: 'i1',
              name: 'es `teh`',
              amount: 10000,
              assignees: ['p1', 'p2'],
            ),
          ],
        ),
        shares: const {'p1': 5000, 'p2': 5000},
        grandTotal: 10000,
      );
      final teks = SplitShareFormatter.format(split: r, s: _s('id'));
      expect(teks, startsWith('Promo akhir bulan · '));
      expect(teks, contains('Raka: Rp 5.000\nes teh (1/2)'));
      expect(teks, isNot(matches(RegExp(r'[*_~`]'))));
    },
  );

  test('T6.17 · angka dari SNAPSHOT, bukan hitung ulang (S-B6)', () {
    // Snapshot sengaja berbeda dari hasil kalkulator saat ini (Σ tetap 97.902).
    final r = _rec(
      title: 'Warung Bu Tini',
      draft: _warung.payload.draft,
      shares: const {'p1': 30000, 'p2': 50000, 'p3': 17902},
      grandTotal: 97902,
    );
    final teks = SplitShareFormatter.format(split: r, s: _s('id'));
    expect(teks, contains('Raka: Rp 50.000'));
    expect(teks, contains('Sinta: Rp 17.902'));
    expect(teks, contains('Devano: Rp 30.000 (yang bayar)'));
  });

  test('T6.18 · satu format tanggal untuk kedua mode (S-D4)', () {
    final pola = RegExp(r'^.+ · [A-Z][a-z]+, \d{1,2} [A-Z][a-z]{2} \d{4}$');
    final rata = _rataRec(
      const [_aku, _raka],
      const {'p1': 10000, 'p2': 10000},
      20000,
    );
    for (final r in [_warung, rata]) {
      expect(
        SplitShareFormatter.format(split: r, s: _s('id')).split('\n').first,
        matches(pola),
      );
    }
  });

  test(
    'T6.19 · splitDisplayTitle: kosong → default per locale; terisi → apa adanya (S-D3)',
    () {
      expect(
        splitDisplayTitle(title: '', dayKey: 20260924, s: _s('id')),
        'Patungan 24 Sep',
      );
      expect(
        splitDisplayTitle(title: '  ', dayKey: 20260924, s: _s('en')),
        'Split Sep 24',
      );
      expect(
        splitDisplayTitle(title: 'Galon', dayKey: 20260924, s: _s('en')),
        'Galon',
      );
    },
  );

  test(
    'T6.20 · percent: maks 2 desimal, nol belakang dibuang, pemisah per locale',
    () {
      expect(SplitShareFormatter.percent(1100, 'id'), '11');
      expect(SplitShareFormatter.percent(1150, 'id'), '11,5');
      expect(SplitShareFormatter.percent(1150, 'en'), '11.5');
      expect(SplitShareFormatter.percent(1125, 'id'), '11,25');
      expect(SplitShareFormatter.percent(5, 'en'), '0.05');
      expect(SplitShareFormatter.percent(1000, 'en'), '10');
    },
  );

  test(
    'T6.21 · content.sharerCount = jumlah penanggung (S-E2) & people Per item lengkap',
    () {
      final c = SplitShareFormatter.content(split: _warung, s: _s('id'));
      expect(c.sharerCount, 3);
      expect(c.people.map((l) => l.name), ['Raka', 'Sinta', 'Devano']);
      expect(c.people.last.isPayer, isTrue);
    },
  );

  test('T6.22 · "Per orang": seri mayoritas → nilai lebih kecil (L2)', () {
    final r = _rataRec(
      const [_aku, _raka],
      const {'p1': 10001, 'p2': 10000},
      20001,
    );
    expect(
      SplitShareFormatter.format(split: r, s: _s('id')),
      contains('Per orang Rp 10.000\nDevano: Rp 10.001 (yang bayar)'),
    );
  });

  test(
    'T6.23 · V7: ">" di AWAL nama/judul/item dibuang (penanda kutipan WA)',
    () {
      final r = _rec(
        title: '>> Galon',
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [
            _aku,
            SplitParticipant(
              id: 'p2',
              name: '> Raka',
              isMe: false,
              sharing: true,
            ),
          ],
          payerId: 'p1',
          items: [
            SplitItem(
              id: 'i1',
              name: '>es teh',
              amount: 10000,
              assignees: ['p1', 'p2'],
            ),
          ],
        ),
        shares: const {'p1': 5000, 'p2': 5000},
        grandTotal: 10000,
      );
      final baris = SplitShareFormatter.format(
        split: r,
        s: _s('id'),
      ).split('\n');
      expect(baris.first, startsWith('Galon · '));
      expect(baris, contains('Raka: Rp 5.000'));
      expect(baris, contains('es teh (1/2)'));
      expect(baris.where((b) => b.startsWith('>')), isEmpty);
    },
  );

  test(
    'T6.24 · V18: judul kosong — share "Patungan", Riwayat tetap judul default bertanggal',
    () {
      final r = _rataRec(
        const [_aku, _raka],
        const {'p1': 10000, 'p2': 10000},
        20000,
      );
      expect(
        SplitShareFormatter.content(split: r, s: _s('id')).title,
        'Patungan',
      );
      expect(SplitShareFormatter.content(split: r, s: _s('en')).title, 'Split');
      expect(
        splitDisplayTitle(title: '', dayKey: 20260924, s: _s('id')),
        'Patungan 24 Sep',
      );
    },
  );

  test(
    'T6.25 · V17: substitusi placeholder SATU-LINTASAN — nilai sisipan tak dipindai ulang',
    () {
      // Nominal tak pernah berkurung kurawal; ini menguji MEKANISME `_isi` yang juga
      // dipakai getter bernama/berjudul pengguna (Task 16).
      expect(_s('id').equalHeader('{n}', 3), 'Total {n} dibagi 3 orang');
    },
  );

  test(
    'T6.26 · satu komponen biaya (hanya PPN) → tanpa kata sambung (_joinList arm 1)',
    () {
      // 30.000 + 20.000 = 50.000; PPN 11% = 5.500; total 55.500 (33.300 + 22.200).
      final r = _rec(
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [_aku, _raka],
          payerId: 'p1',
          items: _duaItem,
          taxBp: 1100,
        ),
        shares: const {'p1': 33300, 'p2': 22200},
        grandTotal: 55500,
      );
      final id = SplitShareFormatter.format(split: r, s: _s('id')).split('\n');
      expect(id[id.length - 2], 'Total Rp 55.500');
      expect(id.last, 'Termasuk PPN 11%, dibagi sesuai pesanan.');
      expect(
        SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
        'Includes tax 11%, split by order.',
      );
    },
  );

  test(
    'T6.27 · satu komponen biaya (hanya service) → tanpa kata sambung, service terpasang',
    () {
      // 50.000 + service 5% (2.500) = 52.500 (31.500 + 21.000); PPN 0.
      final r = _rec(
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [_aku, _raka],
          payerId: 'p1',
          items: _duaItem,
          serviceBp: 500,
        ),
        shares: const {'p1': 31500, 'p2': 21000},
        grandTotal: 52500,
      );
      final id = SplitShareFormatter.format(split: r, s: _s('id')).split('\n');
      expect(id[id.length - 2], 'Total Rp 52.500');
      expect(id.last, 'Termasuk service 5%, dibagi sesuai pesanan.');
      expect(
        SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
        'Includes service 5%, split by order.',
      );
    },
  );

  test(
    'T6.28 · override aktif TANPA persen & TANPA diskon → tetap kalimat umum (presedensi)',
    () {
      // Bentuk override paling lazim: pengguna hanya mengetik "Total di struk".
      // 50.000 item → total struk 55.000 (33.000 + 22.000).
      final r = _rec(
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [_aku, _raka],
          payerId: 'p1',
          items: _duaItem,
          totalOverride: 55000,
        ),
        shares: const {'p1': 33000, 'p2': 22000},
        grandTotal: 55000,
      );
      expect(SplitShareFormatter.format(split: r, s: _s('id')), '''
Patungan · Kamis, 24 Sep 2026

Raka: Rp 22.000
mie

Devano: Rp 33.000 (yang bayar)
nasi

Total Rp 55.000
Termasuk pajak dan biaya lain sesuai struk, dibagi sesuai pesanan.''');
      expect(
        SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
        'Includes tax and other charges per receipt, split by order.',
      );
    },
  );

  test(
    'T6.29 · override aktif + diskon, tanpa persen → kalimat umum menang atas "Sudah dipotong diskon"',
    () {
      final r = _rec(
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [_aku, _raka],
          payerId: 'p1',
          items: _duaItem,
          discount: 10000,
          totalOverride: 55000,
        ),
        shares: const {'p1': 33000, 'p2': 22000},
        grandTotal: 55000,
      );
      final id = SplitShareFormatter.format(split: r, s: _s('id')).split('\n');
      expect(id[id.length - 2], 'Total Rp 55.000');
      expect(
        id.last,
        'Termasuk pajak dan biaya lain sesuai struk, dibagi sesuai pesanan.',
      );
      expect(
        SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
        'Includes tax and other charges per receipt, split by order.',
      );
    },
  );

  test(
    'T6.30 · V7: ">" BERULANG (dipisah spasi/format WA) di awal dibuang seluruhnya',
    () {
      final r = _rec(
        title: '> > Galon',
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [
            _aku,
            SplitParticipant(
              id: 'p2',
              name: '>>  > Raka',
              isMe: false,
              sharing: true,
            ),
          ],
          payerId: 'p1',
          items: [
            SplitItem(
              id: 'i1',
              name: '> *>es teh',
              amount: 10000,
              assignees: ['p1', 'p2'],
            ),
          ],
        ),
        shares: const {'p1': 5000, 'p2': 5000},
        grandTotal: 10000,
      );
      final baris = SplitShareFormatter.format(
        split: r,
        s: _s('id'),
      ).split('\n');
      expect(baris.first, startsWith('Galon · '));
      expect(baris, contains('Raka: Rp 5.000'));
      expect(baris, contains('es teh (1/2)'));
      expect(baris.where((b) => b.startsWith('>')), isEmpty);
      // `>` hanya dibuang di AWAL: yang di tengah tetap (bukan penanda kutipan).
      expect(SplitShareFormatter.clean('> > Raka'), 'Raka');
      expect(SplitShareFormatter.clean('>>  > Raka'), 'Raka');
      expect(SplitShareFormatter.clean('>  >x'), 'x');
      expect(SplitShareFormatter.clean('Raka > Sinta'), 'Raka > Sinta');
    },
  );

  test(
    'T6.31 · D1: judul yang KOSONG SESUDAH clean() ("***", "~ _", ">") → "Patungan"/"Split", bukan baris " · tanggal"',
    () {
      for (final judul in ['***', '~ _', '`', '>', '> >', ' * _ ']) {
        final r = _rataRec(
          const [_aku, _raka],
          const {'p1': 10000, 'p2': 10000},
          20000,
          title: judul,
        );
        expect(
          SplitShareFormatter.content(split: r, s: _s('id')).title,
          'Patungan',
          reason: 'judul "$judul" (ID)',
        );
        expect(
          SplitShareFormatter.content(split: r, s: _s('en')).title,
          'Split',
          reason: 'judul "$judul" (EN)',
        );
        expect(
          SplitShareFormatter.format(split: r, s: _s('id')).split('\n').first,
          'Patungan · Kamis, 24 Sep 2026',
          reason: 'judul "$judul" (ID)',
        );
        expect(
          SplitShareFormatter.format(split: r, s: _s('en')).split('\n').first,
          'Split · Thursday, Sep 24, 2026',
          reason: 'judul "$judul" (EN)',
        );
      }
    },
  );

  test(
    'T6.32 · D1: judul yang masih berisi teks sesudah clean() tidak diganti (tak regresi T6.16)',
    () {
      final r = _rataRec(
        const [_aku, _raka],
        const {'p1': 10000, 'p2': 10000},
        20000,
        title: '  *Galon*  ',
      );
      expect(
        SplitShareFormatter.format(split: r, s: _s('id')).split('\n').first,
        'Galon · Kamis, 24 Sep 2026',
      );
    },
  );

  test(
    'T6.33 · D1: meName yang kosong sesudah clean() ("*_*", " * ") → nama Aku memakai s.me ("Aku"/"Me")',
    () {
      for (final meName in ['*_*', ' * ', '>']) {
        final r = _rec(
          draft: const SplitDraft(
            mode: SplitMode.equal,
            participants: [_aku, _raka],
            payerId: 'p1',
            equalTotal: 20000,
          ),
          shares: const {'p1': 10000, 'p2': 10000},
          grandTotal: 20000,
          meName: meName,
        );
        expect(
          SplitShareFormatter.format(split: r, s: _s('id')).split('\n').last,
          'Raka, Aku (yang bayar)',
          reason: 'meName "$meName" (ID)',
        );
        expect(
          SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
          'Raka, Me (paid)',
          reason: 'meName "$meName" (EN)',
        );
      }
    },
  );

  test(
    'T6.34 · D1: nama Aku pembayar-talangi yang kosong sesudah clean() → baris "Dibayar dulu oleh" memakai s.me',
    () {
      final r = _rec(
        draft: const SplitDraft(
          mode: SplitMode.equal,
          participants: [_akuTalangi, _raka, _sinta],
          payerId: 'p1',
          equalTotal: 20000,
        ),
        shares: const {'p2': 10000, 'p3': 10000},
        grandTotal: 20000,
        meName: '*_*',
      );
      expect(
        SplitShareFormatter.format(split: r, s: _s('id')).split('\n').last,
        'Dibayar dulu oleh Aku.',
      );
      expect(
        SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
        'Paid upfront by Me.',
      );
    },
  );

  test(
    'T6.35 · D2: urutan baris Per item — total, baris biaya, LALU "Dibayar dulu oleh" (pembayar tak menanggung + PPN)',
    () {
      // 20.000 + 15.000 = 35.000; PPN 11% = 3.850; total 38.850 (22.200 + 16.650).
      final r = _rec(
        draft: const SplitDraft(
          mode: SplitMode.itemized,
          participants: [_akuTalangi, _raka, _sinta],
          payerId: 'p1',
          items: [
            SplitItem(id: 'i1', name: 'ayam', amount: 20000, assignees: ['p2']),
            SplitItem(id: 'i2', name: 'soto', amount: 15000, assignees: ['p3']),
          ],
          taxBp: 1100,
        ),
        shares: const {'p2': 22200, 'p3': 16650},
        grandTotal: 38850,
      );
      expect(SplitShareFormatter.format(split: r, s: _s('id')), '''
Patungan · Kamis, 24 Sep 2026

Raka: Rp 22.200
ayam

Sinta: Rp 16.650
soto

Total Rp 38.850
Termasuk PPN 11%, dibagi sesuai pesanan.
Dibayar dulu oleh Devano.''');
      expect(SplitShareFormatter.format(split: r, s: _s('en')), '''
Split · Thursday, Sep 24, 2026

Raka: Rp 22.200
ayam

Sinta: Rp 16.650
soto

Total Rp 38.850
Includes tax 11%, split by order.
Paid upfront by Devano.''');
    },
  );

  group('#304 — nama teman yang kosong sesudah dibersihkan', () {
    const bintang = SplitParticipant(
      id: 'p2',
      name: '*',
      isMe: false,
      sharing: true,
    );
    const garis = SplitParticipant(
      id: 'p3',
      name: '~ _',
      isMe: false,
      sharing: true,
    );
    final r = _rec(
      draft: const SplitDraft(
        mode: SplitMode.equal,
        participants: [_aku, bintang, garis],
        payerId: 'p1',
        equalTotal: 30000,
      ),
      shares: const {'p1': 10000, 'p2': 10000, 'p3': 10000},
      grandTotal: 30000,
    );

    test('F1 · jatuh ke "Teman n"/"Friend n" bernomor, bukan nama mentah', () {
      expect(
        SplitShareFormatter.format(split: r, s: _s('id')).split('\n').last,
        'Teman 1, Teman 2, Devano (yang bayar)',
      );
      expect(
        SplitShareFormatter.format(split: r, s: _s('en')).split('\n').last,
        'Friend 1, Friend 2, Devano (paid)',
      );
    });
  });
}
