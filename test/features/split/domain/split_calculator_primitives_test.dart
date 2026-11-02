import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/features/split/domain/entities/split_item.dart';
import 'package:penyintas_app/features/split/domain/entities/split_participant.dart';
import 'package:penyintas_app/features/split/domain/services/split_calculator.dart';

const _devano = SplitParticipant(id: 'p1', name: '', isMe: true, sharing: true);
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

// Contoh struk §5.1: es teh 9.000 dibagi tiga.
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

void main() {
  test('T3.1 · bulat = half-up integer tunggal', () {
    expect(SplitCalculator.bulat(84000, 500), 4200);
    expect(SplitCalculator.bulat(1, 5000), 1); // 0,5 → 1
    expect(SplitCalculator.bulat(3, 5000), 2); // 1,5 → 2
    expect(SplitCalculator.bulat(1, 4999), 0); // 0,4999 → 0
    expect(SplitCalculator.bulat(88200, 1100), 9702);
  });

  test('T3.2 · hitungBantu contoh §5.1 = 97.902', () {
    expect(
      SplitCalculator.hitungBantu(
        subtotal: 84000,
        taxBp: 1100,
        serviceBp: 500,
        discount: 0,
      ),
      97902,
    );
  });

  test('T3.3 · hitungBantu contoh payload §6.3 = 34.965', () {
    expect(
      SplitCalculator.hitungBantu(
        subtotal: 30000,
        taxBp: 1100,
        serviceBp: 500,
        discount: 0,
      ),
      34965,
    );
  });

  test(
    'T3.4 · hitungBantu dengan diskon: PPN atas (subtotal + service − diskon)',
    () {
      // 50.000 + 2.500 − 10.000 = 42.500; PPN 11,5% = bulat(42.500, 1.150) = 4.888.
      expect(
        SplitCalculator.hitungBantu(
          subtotal: 50000,
          taxBp: 1150,
          serviceBp: 500,
          discount: 10000,
        ),
        47388,
      );
    },
  );

  test('T3.5 · personSubtotals contoh §5.1: 43.000 / 11.000 / 30.000', () {
    final s = SplitCalculator.personSubtotals(
      participants: const [_devano, _raka, _sinta],
      items: _itemsWarung,
      payerId: 'p1',
    );
    expect(s, {'p1': 30000, 'p2': 43000, 'p3': 11000});
  });

  test('T3.6 · sisa item → pembayar bila ia penerima item itu', () {
    final s = SplitCalculator.personSubtotals(
      participants: const [_devano, _raka, _sinta],
      items: const [
        SplitItem(
          id: 'i1',
          name: 'galon',
          amount: 10000,
          assignees: ['p2', 'p3', 'p1'],
        ),
      ],
      payerId: 'p1',
    );
    expect(s, {'p1': 3334, 'p2': 3333, 'p3': 3333});
  });

  test(
    'T3.6b · sisa item → pembayar walau BUKAN penerima pertama menurut urutan peserta',
    () {
      final s = SplitCalculator.personSubtotals(
        participants: const [_devano, _raka, _sinta],
        items: const [
          SplitItem(
            id: 'i1',
            name: 'galon',
            amount: 10000,
            assignees: ['p1', 'p2', 'p3'],
          ),
        ],
        payerId: 'p2',
      );
      expect(s, {'p1': 3333, 'p2': 3334, 'p3': 3333});
    },
  );

  test(
    'T3.7 · sisa item → penerima pertama MENURUT URUTAN PESERTA bila pembayar bukan penerima',
    () {
      final s = SplitCalculator.personSubtotals(
        participants: const [_devano, _raka, _sinta],
        // Urutan assignees sengaja terbalik — yang menentukan urutan PESERTA.
        items: const [
          SplitItem(
            id: 'i1',
            name: 'galon',
            amount: 10001,
            assignees: ['p3', 'p2'],
          ),
        ],
        payerId: 'p1',
      );
      expect(s, {'p1': 0, 'p2': 5001, 'p3': 5000});
    },
  );

  test(
    'T3.8 · itemizedShares contoh §5.1: 50.116 / 12.820 / 34.966 (sisa → pembayar)',
    () {
      final shares = SplitCalculator.itemizedShares(
        personSubtotals: const {'p1': 30000, 'p2': 43000, 'p3': 11000},
        sharerOrder: const ['p1', 'p2', 'p3'],
        subtotal: 84000,
        grandTotal: 97902,
        payerId: 'p1',
      );
      expect(shares, {'p1': 34966, 'p2': 50116, 'p3': 12820});
    },
  );

  test('T3.9 · override 97.440: 49.880 / 12.760 / 34.800, sisa 0', () {
    final shares = SplitCalculator.itemizedShares(
      personSubtotals: const {'p1': 30000, 'p2': 43000, 'p3': 11000},
      sharerOrder: const ['p1', 'p2', 'p3'],
      subtotal: 84000,
      grandTotal: 97440,
      payerId: 'p1',
    );
    expect(shares, {'p1': 34800, 'p2': 49880, 'p3': 12760});
  });

  test('T3.10 · payload §6.3: 29.138 / 5.827', () {
    final shares = SplitCalculator.itemizedShares(
      personSubtotals: const {'p1': 25000, 'p2': 5000},
      sharerOrder: const ['p1', 'p2'],
      subtotal: 30000,
      grandTotal: 34965,
      payerId: 'p1',
    );
    expect(shares, {'p1': 29138, 'p2': 5827});
  });

  test('T3.11 · Rata 100.000/3 dan 100.001/3 — sisa ke pembayar', () {
    expect(
      SplitCalculator.equalShares(
        grandTotal: 100000,
        sharerOrder: const ['p1', 'p2', 'p3'],
        payerId: 'p1',
      ),
      {'p1': 33334, 'p2': 33333, 'p3': 33333},
    );
    expect(
      SplitCalculator.equalShares(
        grandTotal: 100001,
        sharerOrder: const ['p1', 'p2', 'p3'],
        payerId: 'p1',
      ),
      {'p1': 33335, 'p2': 33333, 'p3': 33333},
    );
  });

  test(
    'T3.12 · R3 cabang 2: pembayar berbagian dasar 0 → sisa ke dasar terbesar; seri → urutan',
    () {
      expect(
        SplitCalculator.allocateRemainder(
          bases: const {'p1': 0, 'p2': 5, 'p3': 5},
          sharerOrder: const ['p1', 'p2', 'p3'],
          payerId: 'p1',
          grandTotal: 11,
        ),
        {'p1': 0, 'p2': 6, 'p3': 5},
      );
    },
  );

  test(
    'T3.13 · pembayar bukan penanggung → tak punya kunci; sisa ke dasar terbesar',
    () {
      final shares = SplitCalculator.equalShares(
        grandTotal: 100000,
        sharerOrder: const ['p2', 'p3', 'p4'],
        payerId: 'p1',
      );
      expect(shares, {'p2': 33334, 'p3': 33333, 'p4': 33333});
      expect(shares.containsKey('p1'), isFalse);
    },
  );

  test('T3.14 · batas int64: subtotal 10⁹ × grandTotal 10⁹ tanpa overflow', () {
    final shares = SplitCalculator.itemizedShares(
      personSubtotals: const {'p1': 1000000000},
      sharerOrder: const ['p1'],
      subtotal: 1000000000,
      grandTotal: 1000000000,
      payerId: 'p1',
    );
    expect(shares, {'p1': 1000000000});
    // Pajak 40% + service 40% atas 10⁹ dihitung tanpa overflow (penolakannya
    // = totalTooLarge, dikunci Task 4).
    expect(
      SplitCalculator.hitungBantu(
        subtotal: 1000000000,
        taxBp: 4000,
        serviceBp: 4000,
        discount: 0,
      ),
      1960000000,
    );
  });

  test(
    'T3.P · properti: Σ bagian == grandTotal, semua ≥ 0, kunci == penanggung',
    () {
      final rnd = Random(20261012);
      for (var n = 0; n < 3000; n++) {
        final k = 1 + rnd.nextInt(20);
        final urutan = [for (var i = 0; i < k; i++) 'p$i'];
        final per = {for (final id in urutan) id: rnd.nextInt(50000000)};
        final subtotal = per.values.fold(0, (a, b) => a + b);
        if (subtotal == 0) continue;
        final grand = 1 + rnd.nextInt(1000000000);
        final payer = rnd.nextBool()
            ? urutan[rnd.nextInt(k)]
            : 'bukan-penanggung';
        final shares = SplitCalculator.itemizedShares(
          personSubtotals: per,
          sharerOrder: urutan,
          subtotal: subtotal,
          grandTotal: grand,
          payerId: payer,
        );
        expect(
          shares.values.fold(0, (a, b) => a + b),
          grand,
          reason: 'iterasi $n',
        );
        expect(
          shares.values.every((v) => v >= 0),
          isTrue,
          reason: 'iterasi $n',
        );
        expect(shares.keys.toSet(), urutan.toSet(), reason: 'iterasi $n');
      }
    },
  );
}
