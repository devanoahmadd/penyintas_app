import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:penyintas_app/core/database/app_database.dart';
import 'package:sqlite3/sqlite3.dart';

// Bentuk MINIMAL tabel `transactions` di skema v17 (kolom s.d.
// source_split_id). Blok `if (from < 18)` hanya menambah dua kolom di sini.
const _createTransactionsV17 = '''
  CREATE TABLE transactions (
    tx_id TEXT NOT NULL PRIMARY KEY,
    amount INTEGER NOT NULL,
    category TEXT NOT NULL,
    type TEXT NOT NULL,
    note TEXT,
    date INTEGER NOT NULL,
    is_fixed INTEGER NOT NULL DEFAULT 0,
    is_synced INTEGER NOT NULL DEFAULT 0,
    synced_at INTEGER,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    goal_id INTEGER,
    source_bill_id INTEGER,
    source_split_id TEXT
  )
''';

void main() {
  group('migrasi 17 → 18', () {
    late Database raw;

    setUp(() {
      raw = sqlite3.openInMemory();
      raw.execute(_createTransactionsV17);
      // Transaksi milik pengguna lama — WAJIB selamat melewati migrasi.
      raw.execute(
        "INSERT INTO transactions (tx_id, amount, category, type, date, "
        "created_at, updated_at, goal_id) VALUES ('tx-lama', 50000, 'food', "
        "'income', 1790000000, 1790000000, 1790000000, 3)",
      );
      raw.execute('PRAGMA user_version = 17');
    });

    tearDown(() => raw.close());

    /// Buka, jalankan migrasinya, lalu tutup lagi. `raw` tetap terbuka supaya
    /// bisa diperiksa dan dibuka ulang.
    Future<void> buka() async {
      final db = AppDatabase(
        NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
      );
      try {
        await db.customSelect('SELECT 1').get();
      } finally {
        await db.close();
      }
    }

    List<String> kolom() => raw
        .select("PRAGMA table_info('transactions')")
        .map((r) => r['name'] as String)
        .toList();

    int versi() => raw.select('PRAGMA user_version').first.values.first as int;

    test('17 → 18 menambah dua kolom kosong, baris lama utuh', () async {
      await buka();
      final r = raw
          .select("SELECT * FROM transactions WHERE tx_id = 'tx-lama'")
          .first;
      expect(kolom(), containsAll(['goal_cloud_id', 'source_bill_cloud_id']));
      expect(
        [
          r['amount'],
          r['goal_id'],
          r['goal_cloud_id'],
          r['source_bill_cloud_id'],
        ],
        [50000, 3, null, null],
      );
      expect(versi(), 18);
    });

    test(
      'putus di tengah → tidak ada yang berubah, lalu berhasil saat dibuka lagi',
      () async {
        // Kolom generated tidak tampil di `table_info`, jadi pemeriksaannya
        // lolos dan `ALTER TABLE` kedua gagal karena nama ganda.
        raw.execute(
          "ALTER TABLE transactions ADD COLUMN source_bill_cloud_id TEXT "
          "GENERATED ALWAYS AS ('x') VIRTUAL",
        );
        await expectLater(buka(), throwsA(isA<SqliteException>()));
        expect(kolom(), isNot(contains('goal_cloud_id')));
        expect(versi(), 17);

        raw.execute(
          'ALTER TABLE transactions DROP COLUMN source_bill_cloud_id',
        );
        await buka();
        expect(kolom(), containsAll(['goal_cloud_id', 'source_bill_cloud_id']));
      },
    );

    test('kolom sudah ada tetapi versi masih 17 → tetap terbuka', () async {
      raw.execute('ALTER TABLE transactions ADD COLUMN goal_cloud_id TEXT');
      await buka();
      expect(kolom().where((k) => k == 'goal_cloud_id'), hasLength(1));
      expect(versi(), 18);
    });

    test(
      'pemasangan baru punya kolom yang sama dengan hasil upgrade',
      () async {
        await buka();
        final baru = AppDatabase(NativeDatabase.memory());
        addTearDown(baru.close);
        final rows = await baru
            .customSelect("PRAGMA table_info('transactions')")
            .get();
        expect(kolom(), containsAll(['goal_cloud_id', 'source_bill_cloud_id']));
        expect(
          rows.map((r) => r.read<String>('name')).toSet(),
          kolom().toSet(),
        );
      },
    );
  });
}
